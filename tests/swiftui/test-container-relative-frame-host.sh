#!/usr/bin/env bash
# Compile the complete production sizing overloads. Host View captures the
# closure instead of claiming native SwiftUI layout.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/ContainerRelativeFrame.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/RelativeFrameSizing.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = "public extension View {\n"
end = """    func containerRelativeFrame(
        _ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat"""
assert source.count(start) == 1 and source.count(end) == 1
assert source.index(start) < source.index(end)
Path(sys.argv[2]).write_text("import Foundation\n" + source[source.index(start):source.index(end)] + "}\n")
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    "$work/RelativeFrameSizing.swift" "$here/ContainerRelativeFrameHostTests.swift" -o "$work/relative-frame-host"
"$work/relative-frame-host"
