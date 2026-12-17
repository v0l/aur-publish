#!/bin/bash
set -euo pipefail

IMAGE=${AUR_IMAGE:-archlinux:base-devel}
HOST=aur.archlinux.org
HOST_KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEuBKrPzbawxA/k2g6NcyV5jmqwJ2s+zpgZGZ7tpLIcN'
HOST_FPR='SHA256:RFzBCUItH9LZS0cKB5UE6ceAYhBD5C8GeOBip8Z11+4'
here=$(cd "$(dirname "$0")" && pwd)

die() { echo "publish-aur: $*" >&2; exit 1; }
log() { echo "publish-aur: $*" >&2; }

if [[ $# -ne 5 ]]; then
    cat >&2 <<EOF
usage: publish-aur.sh <pkgname> <template> <version> <asset-url-x86_64> <asset-url-aarch64>
env:   AUR_SSH_KEY (private key text), AUR_REMOTE (replaces ssh://aur@$HOST/<pkgname>.git), AUR_IMAGE
EOF
    exit 2
fi
pkgname=$1
template=$(realpath "$2")
version=$3
urls=("$4" "$5")

remote=${AUR_REMOTE:-ssh://aur@$HOST/$pkgname.git}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [[ $remote == ssh://* ]]; then
    [[ -n ${AUR_SSH_KEY:-} ]] || die "an ssh remote needs AUR_SSH_KEY"
    printf '%s\n' "$AUR_SSH_KEY" >"$work/key"
    chmod 600 "$work/key"
    echo "$HOST $HOST_KEY" >"$work/known_hosts"
    got=$(ssh-keygen -lf "$work/known_hosts" | awk '{print $2}')
    [[ $got == "$HOST_FPR" ]] || die "pinned host key is $got, expected $HOST_FPR"
    export GIT_SSH_COMMAND="ssh -i $work/key -o IdentitiesOnly=yes -o UserKnownHostsFile=$work/known_hosts -o StrictHostKeyChecking=yes"
fi

mkdir "$work/assets" "$work/pkg"
assets=()
for url in "${urls[@]}"; do
    file="$work/assets/$(basename "${url%%\?*}")"
    log "downloading $url"
    curl -fsSL --retry 3 -o "$file" "$url" || die "download failed: $url"
    assets+=("$file")
done

"$here/render-pkgbuild.sh" "$template" "$version" "${assets[@]}" >"$work/pkg/PKGBUILD"

log "writing .SRCINFO in $IMAGE"
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$work/pkg:/pkg" -w /pkg "$IMAGE" \
    bash -c 'makepkg --printsrcinfo > .SRCINFO' || die "makepkg --printsrcinfo failed"

log "cloning $remote"
git clone -q "$remote" "$work/repo" 2>/dev/null || die "clone of $remote failed"
cd "$work/repo"

find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -a "$work/pkg/." .
git add -A
if git diff --cached --quiet; then
    log "$pkgname $version is already published, nothing to do"
    exit 0
fi
git -c user.name="${GIT_AUTHOR_NAME:-aur-publish}" -c user.email="${GIT_AUTHOR_EMAIL:-aur-publish@users.noreply.github.com}" commit -q -m "Update to $version"
git push -q origin HEAD:master
log "pushed $pkgname $version"
