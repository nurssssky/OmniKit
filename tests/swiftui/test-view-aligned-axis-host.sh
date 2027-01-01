#!/usr/bin/env bash
# Actual pure ScrollTargetBehavior source, no UIKit/renderer/device.
# Optional argument provides a different source tree (e.g. original baseline).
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
    "$here/ViewAlignedAxisHostStandins.swift" -o "$work/libSwiftUI.so"
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    "$source_dir/ScrollTargetBehavior.swift" "$source_dir/ViewAlignedScrollTargetBehavior.swift" \
    "$here/ViewAlignedAxisLimitTest.swift" -o "$work/ViewAlignedAxisLimitTest"
"$work/ViewAlignedAxisLimitTest"
