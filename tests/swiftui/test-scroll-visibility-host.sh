#!/usr/bin/env bash
# Real production modifier closures + owner-controlled attachment shape and
# main Dispatch queue; plus pure production delivery helper. No device I/O.
# Optional source tree allows running the same probe against the baseline.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/ScrollVisibilityHostSwiftUIStandins.swift" -o "$work/libSwiftUI.so"
inputs=("$source_dir/ScrollVisibilityChange.swift")
if [[ -f "$source_dir/ScrollVisibilityDelivery.swift" ]]; then
    inputs+=("$source_dir/ScrollVisibilityDelivery.swift")
fi
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    "$here/ScrollVisibilityHostAttachmentStandin.swift" "${inputs[@]}" \
    "$here/ScrollVisibilityReattachProbe.swift" -o "$work/ScrollVisibilityReattachProbe"
"$work/ScrollVisibilityReattachProbe"
if [[ -f "$source_dir/ScrollVisibilityDelivery.swift" ]]; then
    "$compiler" -module-cache-path "$work/cache" -O -parse-as-library \
        "$source_dir/ScrollVisibilityDelivery.swift" "$here/ScrollVisibilityDeliveryTest.swift" \
        -o "$work/ScrollVisibilityDeliveryTest"
    "$work/ScrollVisibilityDeliveryTest"
fi
