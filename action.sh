#!/bin/bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
package=${INPUT_PACKAGE:?package is required}
version=${INPUT_VERSION:-}
version=${version:-${GITHUB_REF_NAME:-}}
version=${version#v}
[[ -n $version ]] || { echo "::error::version is empty and there is no tag to take it from"; exit 1; }

if [[ -z ${AUR_SSH_KEY:-} && -z ${AUR_REMOTE:-} ]]; then
    echo "::warning::AUR publish of $package skipped: no SSH key (set the AUR_SSH_KEY secret)"
    exit 0
fi

"$here/publish-aur.sh" "$package" "${INPUT_TEMPLATE:?template is required}" "$version" \
    "${INPUT_X86_64_URL:?x86_64-url is required}" "${INPUT_AARCH64_URL:?aarch64-url is required}"
