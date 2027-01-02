#!/usr/bin/env bash
# Compile the production keyframe math against the existing arithmetic-only
# SwiftUI stand-ins; the native renderer is not involved.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
timeline=${1:-"$source_dir/KeyframeTimeline.swift"}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
build -module-name SwiftUI -parse-as-library -emit-module -emit-library \
    -emit-module-path "$work/SwiftUI.swiftmodule" "$here/AnimationMathHostStandins.swift" \
    -o "$work/libSwiftUI.so"
build -parse-as-library -O -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    "$source_dir/Keyframes.swift" "$source_dir/KeyframeBuilders.swift" "$source_dir/Spring.swift" \
    "$source_dir/UnitCurve.swift" "$timeline" "$here/KeyframeLinearNumericsTest.swift" -o "$work/test"
"$work/test"
