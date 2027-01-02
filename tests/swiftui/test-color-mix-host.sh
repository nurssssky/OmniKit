#!/usr/bin/env bash
# Exercise the real mixing and RGB transfer code. Only framework resolution
# and CGColor transport are replaced; this is not a native rendering test.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=${1:-"$here/../../Tweaks/Compatibility/SwiftUI"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$src" "$work" <<'PY'
from pathlib import Path
import sys
src, work = map(Path, sys.argv[1:])
imports = "import SwiftUI\nimport UIKit\n"
mix = (src / "ColorMix.swift").read_text()
resolve = (src / "ColorResolve.swift").read_text()
if not mix.startswith(imports) or not resolve.startswith(imports):
    raise SystemExit("Color source imports changed")
values, boundary, _ = resolve[len(imports):].partition("        public var cgColor: CGColor {")
if not boundary or "struct Resolved: Hashable, Sendable {" not in values:
    raise SystemExit("Resolved value/CGColor boundary changed")
(work / "ColorMix.swift").write_text("import Foundation\n" + mix[len(imports):])
(work / "ColorValues.swift").write_text("import Foundation\n" + values + "    }\n}\n")
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -use-ld=bfd -module-cache-path "$work/cache" -O \
    "$work/ColorMix.swift" "$work/ColorValues.swift" "$here/ColorMixHostTests.swift" -o "$work/test"
"$work/test"
