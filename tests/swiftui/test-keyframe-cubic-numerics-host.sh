#!/usr/bin/env bash
# Actual production Hermite interpolation and analytic velocity. Uses
# stand-ins only for SwiftUI scalar/vector shapes, never the math itself.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
build -module-name SwiftUI -parse-as-library -emit-module -emit-library \
    -emit-module-path "$work/SwiftUI.swiftmodule" "$here/AnimationMathHostStandins.swift" -o "$work/libSwiftUI.so"
build -parse-as-library -O -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    "$src/Keyframes.swift" "$src/KeyframeBuilders.swift" "$src/Spring.swift" "$src/UnitCurve.swift" \
    "$src/KeyframeTimeline.swift" "$here/KeyframeCubicNumericsTest.swift" -o "$work/client"
"$work/client"
