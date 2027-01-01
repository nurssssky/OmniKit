#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/ContentMargins.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the actual ContainerMargins declaration; the host stand-ins only
# supply UIKit's documented numerical properties, not the production math.
python3 - "$source_file" "$work/ContainerMargins.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = 'struct ContainerMargins: Equatable {'
end = 'private struct MarginKey:'
assert source.count(start) == 1 and source.count(end) == 1
assert source.index(start) < source.index(end)
Path(sys.argv[2]).write_text('import Foundation\n\n' + source[source.index(start):source.index(end)])
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/ContainerMargins.swift" "$here/ContainerMarginsSafeAreaHostTests.swift" \
    -o "$work/container-margins-safearea-host"
"$work/container-margins-safearea-host"
