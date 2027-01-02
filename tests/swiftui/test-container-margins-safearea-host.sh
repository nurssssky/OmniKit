#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/ContentMargins.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the actual writer and measurement declarations together with the
# host stand-ins. One source preserves the writer's private access while
# letting the fixture test the numerical write/measure contract.
python3 - "$source_file" "$here/ContainerMarginsSafeAreaHostTests.swift" "$work/ContainerMargins.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
def declaration(start, end):
    assert source.count(start) == 1 and source.count(end) == 1
    assert source.index(start) < source.index(end)
    return source[source.index(start):source.index(end)]
placement = declaration('public struct ContentMarginPlacement:', '// Own only the edges')
# Capture the actual environment and edge masks chosen by the modifier, without
# pretending to mount UIKit. Keep the same names as the production properties.
modifier = declaration('private struct ScrollMargins: ViewModifier {', 'public extension View {')
body = modifier.split('func body(content: Content) -> some View {', 1)[1]
policy = body.split('return content.environment(', 1)[0]
assert 'return content.environment(' in body and 'var margins = inherited' in policy
selection = """
private func select(_ edges: Edge.Set, _ insets: EdgeInsets?, _ placement: ContentMarginPlacement,
                    _ inherited: ContainerMargins, _ viewport: CGSize?)
    -> (margins: ContainerMargins, content: Edge.Set, indicators: Edge.Set) {
""" + policy + "\nreturn (margins, contentEdges, indicatorEdges)\n}"
writer = declaration('private struct MarginEdits {', 'private struct MarginState {')
measurement = declaration('struct ContainerMargins: Equatable {', 'private struct MarginKey:')
fixture = Path(sys.argv[2]).read_text()
Path(sys.argv[3]).write_text(fixture + '\n' + writer + '\n' + measurement + '\n' + placement + '\n' + selection)
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    "$work/ContainerMargins.swift" -o "$work/container-margins-safearea-host"
"$work/container-margins-safearea-host"
