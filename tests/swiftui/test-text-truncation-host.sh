#!/usr/bin/env bash
# Compile the complete production typesetter with a deterministic Core Text
# width fixture. No UIKit SDK, native shaping, or pixel tests are performed.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextTypesetter.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/TextTypesetter.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import CoreText\nimport Foundation\nimport UIKit\n#if !OMNIKIT_SWIFTUI_PROVIDER\nimport SwiftUI\n#endif\n"
if not source.startswith(header):
    raise ValueError("Unexpected TextTypesetter platform import header")
Path(sys.argv[2]).write_text("import Foundation\nimport CoreFoundation\n" + source[len(header):])
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/TextTypesetter.swift" "$here/TextTruncationHostTests.swift" -o "$work/text-truncation"
"$work/text-truncation"
