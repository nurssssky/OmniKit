#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextRenderer.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the actual RenderText inset and context translation expressions.
# The host has no SwiftUI renderer; stand-ins record the directional padding
# and physical translation rather than reproducing the production calculation.
python3 - "$source_file" "$work/RenderTextPadding.swift" <<'PY'
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
a='        let padding = renderer.displayPadding\n'
b='        let render = snapshot\n'
assert s.count(a) == 1 and s.count(b) == 1 and s.index(a) < s.index(b)
translation = [line.strip() for line in s.splitlines() if 'context.translateBy(x:' in line]
assert len(translation) == 1
left = [line.strip() for line in s.splitlines() if 'let leftPadding =' in line]
assert len(left) <= 1
Path(sys.argv[2]).write_text('''import Foundation

func actualPadding(_ value: EdgeInsets, _ layoutDirection: LayoutDirection) -> (EdgeInsets, CGPoint) {
    let renderer = Renderer(displayPadding: value)
    var context = DrawingContext(environment: DrawingEnvironment(layoutDirection: layoutDirection))
''' + s[s.index(a):s.index(b)] + '\n    ' + '\n    '.join(left + translation) + '\n    return (inset, context.origin)\n}\n')
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/RenderTextPadding.swift" "$here/TextDisplayPaddingHostTests.swift" -o "$work/text-display-padding-host"
"$work/text-display-padding-host"
