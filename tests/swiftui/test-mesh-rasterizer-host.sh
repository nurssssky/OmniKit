#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/MeshRasterizer.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the actual rasterizer, including its mesh tessellation and
# interpolation. Replace only platform imports and the final CGImage
# adapter: the host stand-ins return raw pixels instead of making a UI image.
python3 - "$source_file" "$work/MeshRasterizer.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
for line in ("import CoreGraphics\n", "import SwiftUI\n"):
    assert source.count(line) == 1, line
    source = source.replace(line, "")
start = "    func image() -> CGImage? {"
end = "\n}\n\nextension MeshGradient {"
assert source.count(start) == 1 and source.count(end) == 1, "Rasterizer adapter changed"
i, j = source.index(start), source.index(end)
assert i < j
source = source[:i] + """    func image() -> CGImage? {
        CGImage(width: Self.side, height: Self.side, pixels: pixels,
                remainingSamples: remainingSamples)
    }
""" + source[j:]
Path(sys.argv[2]).write_text(source)
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/MeshRasterizer.swift" "$here/MeshRasterizerHostTests.swift" -o "$work/mesh-host"
"$work/mesh-host"
