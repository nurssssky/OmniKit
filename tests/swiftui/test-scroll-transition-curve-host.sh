#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
configuration_file=${1:-"$source_dir/ScrollTransition.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the complete actual phase/configuration definitions and actual
# UnitCurve solver, without needing a host SwiftUI/UIKit renderer.
python3 - "$configuration_file" "$work/ScrollTransitionConfiguration.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = '@frozen\npublic enum ScrollTransitionPhase:'
end = 'private struct ScrollProgress:'
assert source.count(start) == 1 and source.count(end) == 1
assert source.index(start) < source.index(end)
Path(sys.argv[2]).write_text('import Foundation\n\n' + source[source.index(start):source.index(end)] + '''
extension Animation { public static let `default` = Animation() }
// Expose this test-only adapter in the same file as the fileprivate method.
func edgeWeight(_ configuration: ScrollTransitionConfiguration,
                distance: Double, item: Double, viewport: Double) -> Double {
    configuration.amount(distance: distance, item: item, viewport: viewport)
}
''')
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -D OMNIKIT_SWIFTUI_PROVIDER \
    -O -module-cache-path "$work/cache" \
    "$here/AnimationMathHostStandins.swift" "$source_dir/UnitCurve.swift" \
    "$work/ScrollTransitionConfiguration.swift" "$here/ScrollTransitionCurveHostTests.swift" \
    -o "$work/scroll-transition-curve-host"
"$work/scroll-transition-curve-host"
