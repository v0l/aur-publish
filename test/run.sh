#!/bin/bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
IMAGE=${AUR_IMAGE:-archlinux:base-devel}
TAG=${TEST_TAG:-v0.2.2}
REPO=v0l/cycler
BASE=https://github.com/$REPO/releases/download/$TAG
VERSION=${TAG#v}
ASSET=cycler-$TAG

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sed -e 's/@NAME@/cycler/g' -e "s#@REPO@#$REPO#g" -e 's/@LICENSE@/GPL-3.0-or-later/' \
    -e 's/@DESCRIPTION@/Cycler, prebuilt release/' -e 's/@DEPENDS@/glibc dbus systemd-libs/' \
    -e 's/@BINARIES@/cycler cycler-ui/' "$root/templates/PKGBUILD.bin.in" >"$work/PKGBUILD.in"

mkdir "$work/assets"
for arch in x86_64 aarch64; do
    curl -fsSL -o "$work/assets/$ASSET-$arch-unknown-linux-gnu.tar.gz" "$BASE/$ASSET-$arch-unknown-linux-gnu.tar.gz"
done
rendered=$("$root/render-pkgbuild.sh" "$work/PKGBUILD.in" "$VERSION" "$work"/assets/*)
for arch in x86_64 aarch64; do
    want=$(sha256sum "$work/assets/$ASSET-$arch-unknown-linux-gnu.tar.gz")
    grep -q "sha256sums_$arch=('${want%% *}')" <<<"$rendered" || fail "sha256 of $arch not in the PKGBUILD"
done
grep -q "^pkgver=$VERSION\$" <<<"$rendered" || fail "pkgver not rendered"
if "$root/render-pkgbuild.sh" "$work/PKGBUILD.in" "$VERSION" "$work/assets/$ASSET-x86_64-unknown-linux-gnu.tar.gz" 2>/dev/null; then fail "one asset was accepted"; fi
pass "render-pkgbuild takes the sha256 from the assets"

git init -q --bare -b master "$work/aur.git"
export AUR_REMOTE="file://$work/aur.git"

env -u AUR_SSH_KEY INPUT_PACKAGE=cycler-bin INPUT_TEMPLATE="$work/PKGBUILD.in" INPUT_VERSION="$VERSION" \
    INPUT_X86_64_URL=x INPUT_AARCH64_URL=y AUR_REMOTE= "$root/action.sh" | grep -q '^::warning::AUR publish of cycler-bin skipped' \
    || fail "empty key was not skipped with a warning"
pass "empty key is skipped with a warning"

out=$(env -u AUR_SSH_KEY AUR_REMOTE="ssh://aur@127.0.0.1/none.git" "$root/publish-aur.sh" cycler-bin "$work/PKGBUILD.in" "$VERSION" x y 2>&1 || true)
grep -q 'needs AUR_SSH_KEY' <<<"$out" || fail "ssh remote without a key did not refuse"
pass "ssh remote without a key refuses"

"$root/publish-aur.sh" cycler-bin "$work/PKGBUILD.in" "$VERSION" \
    "$BASE/$ASSET-x86_64-unknown-linux-gnu.tar.gz" "$BASE/$ASSET-aarch64-unknown-linux-gnu.tar.gz"

git clone -q "$AUR_REMOTE" "$work/check"
[[ $(git -C "$work/check" log -1 --format=%s) == "Update to $VERSION" ]] || fail "commit subject"
[[ $(git -C "$work/check" ls-files | LC_ALL=C sort | tr '\n' ' ') == ".SRCINFO PKGBUILD " ]] || fail "files in the AUR repo: $(git -C "$work/check" ls-files | tr '\n' ' ')"
grep -q "pkgver = $VERSION" "$work/check/.SRCINFO" || fail ".SRCINFO version"
pass "pushed Update to $VERSION with .SRCINFO and PKGBUILD"

before=$(git -C "$work/check" rev-parse HEAD)
"$root/publish-aur.sh" cycler-bin "$work/PKGBUILD.in" "$VERSION" \
    "$BASE/$ASSET-x86_64-unknown-linux-gnu.tar.gz" "$BASE/$ASSET-aarch64-unknown-linux-gnu.tar.gz"
[[ $(git -C "$work/aur.git" rev-parse master) == "$before" ]] || fail "second publish added a commit"
pass "republishing the same version adds no commit"

docker run --rm -v "$work/check:/aur:ro" -v "$here/container.sh:/container.sh:ro" "$IMAGE" bash /container.sh
