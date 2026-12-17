#!/bin/bash
set -euo pipefail

[[ $# -ge 3 ]] || { echo "usage: render-pkgbuild.sh <template> <version> <asset>..." >&2; exit 2; }
template=$1
version=$2
shift 2

[[ -f $template ]] || { echo "render-pkgbuild: no template $template" >&2; exit 1; }
[[ $version =~ ^[0-9A-Za-z._+]+$ ]] || { echo "render-pkgbuild: bad version $version (a pkgver has no dashes)" >&2; exit 1; }

sha_x86_64=
sha_aarch64=
for asset in "$@"; do
    [[ -f $asset ]] || { echo "render-pkgbuild: no asset $asset" >&2; exit 1; }
    sum=$(sha256sum "$asset")
    sum=${sum%% *}
    case $(basename "$asset") in
        *x86_64*) sha_x86_64=$sum ;;
        *aarch64*) sha_aarch64=$sum ;;
        *) echo "render-pkgbuild: cannot tell the architecture of $asset" >&2; exit 1 ;;
    esac
done

[[ -n $sha_x86_64 ]] || { echo "render-pkgbuild: no x86_64 asset" >&2; exit 1; }
[[ -n $sha_aarch64 ]] || { echo "render-pkgbuild: no aarch64 asset" >&2; exit 1; }

out=$(sed -e "s/@PKGVER@/$version/g" -e "s/@SHA256_X86_64@/$sha_x86_64/g" -e "s/@SHA256_AARCH64@/$sha_aarch64/g" "$template")

left=$(grep -o '@[A-Z0-9_]*@' <<<"$out" | sort -u | tr '\n' ' ' || true)
[[ -z $left ]] || { echo "render-pkgbuild: unresolved placeholders in $template: $left" >&2; exit 1; }

printf '%s\n' "$out"
