#!/usr/bin/env bash
# Exercise actual layout sizing/placement logic with minimal SwiftUI stand-ins.
# UIKit presentation and real native view measurement are not tested here.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source="$here/../../Tweaks/Compatibility/SwiftUI"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$here" "$source" "$work/combined.swift" <<'PY'
from pathlib import Path
import sys
here, source, output = map(Path, sys.argv[1:])
sizing = (source / "PresentationSizing.swift").read_text()
layout = (source / "PresentationLayout.swift").read_text()
header = "import SwiftUI\nimport UIKit\n"
marker = "// Advertise the measured size to UIKit"
if not sizing.startswith("import SwiftUI\n") or not layout.startswith(header) or layout.count(marker) != 1:
    raise SystemExit("Presentation source boundary changed")
output.write_text((here / "PresentationLayoutHostTests.swift").read_text() + "\n" +
                  sizing[len("import SwiftUI\n"):] + "\n" + layout[len(header):].split(marker)[0])
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -use-ld=bfd -module-cache-path "$work/cache" -swift-version 5 \
    -parse-as-library -O "$work/combined.swift" -o "$work/test"
"$work/test"
