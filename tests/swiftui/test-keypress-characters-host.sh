#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/KeyPress.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Replace only the two unavailable platform imports. The input initializer,
# phase handling, key mapping and modifiers are unmodified production code.
python3 - "$source_file" "$work/KeyPress.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
imports = "import SwiftUI\nimport UIKit\n"
if not source.startswith(imports):
    raise ValueError("Unexpected KeyPress platform imports")
Path(sys.argv[2]).write_text(source[len(imports):])
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$work/KeyPress.swift" "$here/KeyPressCharactersHostTest.swift" -o "$work/key-characters"
"$work/key-characters"
