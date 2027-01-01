#!/usr/bin/env bash
# Host-only direct-source UpdateLink diagnostic. No package, modern SDK,
# device, signing, or runtime invocation is required for this compile/link.
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
module="$here/../../Tweaks/Compatibility/UIKit"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
bin="$THEOS/toolchain/linux/iphone/bin"
ld="${LD64_LLD:-$bin/ld64.lld}"
objdump="${LLVM_OBJDUMP:-llvm-objdump}"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Optionally retain one unsigned executable at an explicitly unused path.
# Default remains ephemeral. Never overwrite an existing file or symlink.
output=
validate_output() {
    if [[ -e $output || -L $output || ! -d $(dirname -- "$output") ]]; then
        echo "Output must be an unused file path with an existing parent: $output" >&2
        exit 1
    fi
}
if [[ $# -gt 1 || ( $# -eq 1 && -z ${1:-} ) ]]; then
    echo 'Usage: test-detached-update-link-host.sh [new-output-executable]' >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    output=$(realpath -ms -- "$1")
    validate_output
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work"
"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -O2 \
    -Wall -Wextra -Werror -c "$here/UpdateLinkDetachedClient.m" \
    -o "$work/UpdateLinkDetachedClient.o"
"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -O2 \
    -Wall -Wextra -Werror -c "$module/UpdateActionPhase.m" \
    -o "$work/UpdateActionPhase.o"
"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/UpdateLinkDetachedClient.o" "$work/UpdateActionPhase.o" \
    -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics \
    -lSystem -lobjc -o "$work/UpdateLinkDetachedClient"
"$objdump" --macho --private-headers "$work/UpdateLinkDetachedClient" > "$work/headers"
grep -Eq 'MH_MAGIC_64[[:space:]]+ARM64' "$work/headers"
if grep -q LC_CODE_SIGNATURE "$work/headers"; then
    echo 'Unexpected signature on host-only fixture' >&2
    exit 1
fi
"$objdump" --macho --dylibs-used "$work/UpdateLinkDetachedClient" > "$work/dependencies"
if grep -q libOmniKit "$work/dependencies"; then
    echo 'Direct-source fixture must not link a packaged provider' >&2
    exit 1
fi
echo 'UIKIT_UPDATE_DETACHED_HOST_LINK_PASS source=linked runtime=not-run'
if [[ -n $output ]]; then
    validate_output
    cp -nT -- "$work/UpdateLinkDetachedClient" "$output"
    cmp -- "$work/UpdateLinkDetachedClient" "$output"
    printf 'UIKIT_UPDATE_DETACHED_ARTIFACT_SHA256 '
    sha256sum -- "$output"
fi
