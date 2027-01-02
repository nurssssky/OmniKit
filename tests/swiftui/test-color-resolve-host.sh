#!/usr/bin/env bash
# Compile the actual Resolved value arithmetic without importing Apple-only
# frameworks. No trait, renderer or Core Graphics behavior is simulated.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/ColorResolve.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/ColorValues.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
imports = "import SwiftUI\nimport UIKit\n"
assert source.startswith(imports)
values, boundary, _ = source[len(imports):].partition("        public var cgColor: CGColor {")
assert boundary and "struct Resolved: Hashable, Sendable {" in values
Path(sys.argv[2]).write_text("import Foundation\n" + values + "    }\n}\n")
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -use-ld=bfd -module-cache-path "$work/cache" -O \
    "$work/ColorValues.swift" "$here/ColorResolveHostTests.swift" -o "$work/test"
"$work/test"
