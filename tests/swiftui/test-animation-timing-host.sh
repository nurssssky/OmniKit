#!/usr/bin/env bash
# Test the production duration estimator with synthetic known Mirror fields.
# Host-only: no actual SwiftUI runtime representation or rendering is tested.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/AnimationMathHostStandins.swift" -o "$work/libSwiftUI.so"
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    "$source_dir/Spring.swift" "$source_dir/AnimationCompletion.swift" \
    "$source_dir/AnimationTiming.swift" "$here/AnimationTimingHostTest.swift" \
    -o "$work/AnimationTimingHostTest"
"$work/AnimationTimingHostTest"
