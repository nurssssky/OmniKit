#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/MeshGradient.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the actual ShapeStyle projection method. Host stand-ins capture
# the gradient axis and stops instead of requiring a SwiftUI renderer.
python3 - "$source_file" "$work/MeshProjection.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = "    public func _apply(to shape:"
end = "    public typealias Body"
assert source.count(start) == 1 and source.count(end) == 1, "MeshGradient projection changed"
i, j = source.index(start), source.index(end)
assert i < j
Path(sys.argv[2]).write_text("""import Foundation

struct MeshGradientHost {
    let width: Int
    let height: Int
    let locations: Locations
    let background: Color
    let values: [Color.Resolved]
    func resolved(in environment: EnvironmentValues) -> [Color.Resolved]? { values }
""" + source[i:j] + "}\n")
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/MeshProjection.swift" "$here/MeshProjectionHostTests.swift" -o "$work/mesh-projection-host"
"$work/mesh-projection-host"
