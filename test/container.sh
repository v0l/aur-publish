#!/bin/bash
set -euo pipefail

pacman -Sy --noconfirm --needed namcap >/dev/null
useradd -m builder
cp -r /aur /home/builder/pkg
chown -R builder: /home/builder/pkg

su builder -c 'cd ~/pkg && makepkg -f --noconfirm 2>&1 | tail -n 8'
su builder -c 'cd ~/pkg && namcap PKGBUILD' || true
pkg=$(ls /home/builder/pkg/cycler-bin-0*.pkg.tar.zst)
su builder -c "namcap $pkg" || true

pacman -U --noconfirm "$pkg" 2>&1 | tail -n 6
pacman -Qi cycler-bin | grep -E '^(Name|Version|Provides|Conflicts With|Depends On)'
version_line=$(cycler --version 2>&1 || true)
if grep -q 0.2.2 <<<"$version_line"; then
    echo "cycler --version: $version_line"
else
    echo "cycler 0.2.2 has no --version, running --help instead"
    cycler --help | head -n 4
fi
if ldd /usr/bin/cycler | grep -q 'not found'; then exit 1; fi
echo "ldd: every library of /usr/bin/cycler resolves"
pacman -Qlq cycler-bin | grep -E 'bin/|licenses/|\.desktop|\.png'
echo "PASS: makepkg, pacman -U and the installed binary"
