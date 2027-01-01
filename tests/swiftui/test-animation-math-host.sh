#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# All four independent host checks use one small test-only module exposing
# scalar arithmetic and two platform type shapes. The actual interpolation
# and spring/curve math is compiled directly from production source below.
"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/AnimationMathHostStandins.swift" -o "$work/libSwiftUI.so"

run_test() {
    local name=$1
    shift
    "$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI \
        -Xlinker -rpath -Xlinker "$work" -O "$@" "$here/$name.swift" -o "$work/$name"
    "$work/$name"
}

run_test UnitCurveNumericsTest "$source_dir/UnitCurve.swift"
run_test SpringScaleNumericsTest "$source_dir/Spring.swift"
run_test SpringEdgeProbe "$source_dir/Spring.swift"
run_test KeyframeSpringContinuityTest \
    "$source_dir/Keyframes.swift" "$source_dir/KeyframeBuilders.swift" \
    "$source_dir/Spring.swift" "$source_dir/UnitCurve.swift" "$source_dir/KeyframeTimeline.swift"

run_test KeyframeInterruptionMotionTest \
    "$source_dir/Keyframes.swift" "$source_dir/KeyframeBuilders.swift" \
    "$source_dir/Spring.swift" "$source_dir/UnitCurve.swift" "$source_dir/KeyframeTimeline.swift"

# The playback test exercises the actual timer/cancellation state machine
# using an injected clock and queue. A tiny synchronous publisher shape is
# sufficient on Linux; the ARM64 fixture uses real Combine.
"$compiler" -module-cache-path "$work/cache" -module-name Combine -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/Combine.swiftmodule" \
    "$here/KeyframePlaybackHostCombineStandins.swift" -o "$work/libCombine.so"
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI -lCombine \
    -Xlinker -rpath -Xlinker "$work" -O \
    "$source_dir/Keyframes.swift" "$source_dir/KeyframeBuilders.swift" \
    "$source_dir/Spring.swift" "$source_dir/UnitCurve.swift" "$source_dir/KeyframeTimeline.swift" \
    "$source_dir/KeyframePlayback.swift" "$here/KeyframePlaybackLifecycleTest.swift" \
    -o "$work/KeyframePlaybackLifecycleTest"
"$work/KeyframePlaybackLifecycleTest"
