#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Extract intact production declarations. Only view hierarchy, insets, content
# sizes and bounce flags are supplied by the Foundation/Linux fixture.
python3 - "$src" "$work/GestureSpace.swift" <<'PY'
from pathlib import Path
import sys
src = Path(sys.argv[1])
def declaration(file, start, end):
    text = (src / file).read_text()
    assert text.count(start) == text.count(end) == 1
    return text[text.index(start):text.index(end)]
Path(sys.argv[2]).write_text(
    declaration("CoordinateSpaceProtocol.swift", "struct ScrollViewCoordinateSpaceToken:", "public struct NamedCoordinateSpace:") +
    declaration("GestureCoordinateSpace.swift", "final class GestureSpace {", "private struct GestureSpaceNames:"))
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -use-ld=bfd -module-cache-path "$work/cache" -parse-as-library \
    "$work/GestureSpace.swift" "$here/GestureScrollSpaceHostTests.swift" -o "$work/test"
"$work/test"
