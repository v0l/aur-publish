# aur-publish

GitHub Action and scripts that publish a release to the Arch User Repository as `<project>-bin`, beside [apt-publish](https://github.com/v0l/apt-publish). The package repackages the prebuilt release tarballs (x86_64 and aarch64), so nothing compiles on the user's machine.

## Use

Add `packaging/aur/PKGBUILD.in` to the project, copied from `templates/PKGBUILD.bin.in` with the `@NAME@`, `@REPO@`, `@DESCRIPTION@`, `@LICENSE@`, `@DEPENDS@` and `@BINARIES@` fields filled in by hand. `@PKGVER@`, `@SHA256_X86_64@` and `@SHA256_AARCH64@` stay: they are filled at release time, the checksums from the downloaded assets themselves.

Then one step after the release step:

```yaml
- uses: v0l/aur-publish@v1
  with:
    package: my-app-bin
    template: packaging/aur/PKGBUILD.in
    x86_64-url: https://github.com/${{ github.repository }}/releases/download/${{ github.ref_name }}/my-app-${{ github.ref_name }}-x86_64-unknown-linux-gnu.tar.gz
    aarch64-url: https://github.com/${{ github.repository }}/releases/download/${{ github.ref_name }}/my-app-${{ github.ref_name }}-aarch64-unknown-linux-gnu.tar.gz
    ssh-key: ${{ secrets.AUR_SSH_KEY }}
```

| input | default | |
|---|---|---|
| `package` | | AUR package name |
| `template` | | PKGBUILD template path |
| `version` | tag without the leading `v` | |
| `x86_64-url`, `aarch64-url` | | Release assets. The file name must contain `x86_64` or `aarch64`. |
| `ssh-key` | empty | Private key of the AUR account. With no key the step prints a warning and is skipped. |

Secret `AUR_SSH_KEY` holds the private key, one per repository or one organisation secret. The public key must be added to the AUR account and the package created there first.

The runner needs bash, curl, git, ssh and docker (all on `ubuntu-latest`). `makepkg` runs in `archlinux:base-devel` as a non-root user. The host key of `aur.archlinux.org` is pinned (ed25519, `SHA256:RFzBCUItH9LZS0cKB5UE6ceAYhBD5C8GeOBip8Z11+4`, as listed on https://aur.archlinux.org).

## Scripts

```
render-pkgbuild.sh <template> <version> <asset>...
publish-aur.sh <pkgname> <template> <version> <asset-url-x86_64> <asset-url-aarch64>
```

`AUR_REMOTE` replaces the AUR git remote (the tests use a local bare repo). Publishing the same version twice makes no commit.

## Dependencies

Translate the `Depends` of the release `.deb` to Arch names:

| deb | Arch |
|---|---|
| libc6 | glibc |
| libudev1 | systemd-libs |
| libdbus-1-3 | dbus |
| libasound2 | alsa-lib |
| libfontconfig1 | fontconfig |
| libstdc++6 | gcc-libs |
| zlib1g | zlib |

## Test

```
test/run.sh
```

Downloads the `v0l/cycler` v0.2.2 assets, publishes to a local bare repo, then builds with `makepkg -f`, installs with `pacman -U` and runs the binary in `archlinux:base-devel`, with `namcap` on the PKGBUILD and the package. It never contacts the real AUR. Needs docker and curl.

## License

GPL-3.0-or-later
