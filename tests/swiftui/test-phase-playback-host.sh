#!/usr/bin/env bash
# Actual production PhasePlayback state and Dispatch reentry on a Linux host.
# Test-only SwiftUI/Combine shapes do not emulate native renderer timing.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/PhasePlaybackHostSwiftUIStandins.swift" -o "$work/libSwiftUI.so"
"$compiler" -module-cache-path "$work/cache" -module-name Combine -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/Combine.swiftmodule" \
    "$here/KeyframePlaybackHostCombineStandins.swift" -o "$work/libCombine.so"
for name in PhasePlaybackLifecycleTest PhasePlaybackReentrancyProbe PhasePlaybackCaptureLifetimeTest; do
    "$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI -lCombine \
        -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
        "$source_dir/PhasePlayback.swift" "$here/$name.swift" -o "$work/$name"
    "$work/$name"
done

# PhaseAnimator and KeyframeAnimator share this erased Equatable trigger.
"$compiler" -module-cache-path "$work/cache" -O -parse-as-library \
    "$source_dir/AnimationTrigger.swift" "$here/AnimationTriggerEqualityHostTests.swift" \
    -o "$work/AnimationTriggerEqualityHostTests"
"$work/AnimationTriggerEqualityHostTests"
