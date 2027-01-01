#!/usr/bin/env bash
# Compile the complete production layout value types; only the unavailable
# platform imports are replaced. The test supplies fixed metrics, not shaping.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextLayout.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/TextLayout.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import CoreText\nimport Foundation\nimport UIKit\n#if !OMNIKIT_SWIFTUI_PROVIDER\nimport SwiftUI\n#endif\n"
if not source.startswith(header):
    raise ValueError("Unexpected TextLayout platform import header")
Path(sys.argv[2]).write_text("@preconcurrency import Foundation\nimport CoreFoundation\n" + source[len(header):])
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/TextLayout.swift" "$here/TextLineEqualityHostTests.swift" -o "$work/text-line-equality"
"$work/text-line-equality"
