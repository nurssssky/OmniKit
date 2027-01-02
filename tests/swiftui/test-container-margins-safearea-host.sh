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
writer = declaration('private struct MarginEdits {', 'private struct MarginState {')
measurement = declaration('struct ContainerMargins: Equatable {', 'private struct MarginKey:')
fixture = Path(sys.argv[2]).read_text()
Path(sys.argv[3]).write_text(fixture + '\n' + writer + '\n' + measurement)
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    "$work/ContainerMargins.swift" -o "$work/container-margins-safearea-host"
"$work/container-margins-safearea-host"
