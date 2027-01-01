#!/usr/bin/env bash
# Compile the production sizing strategies; substitute only the unavailable
# SwiftUI value types and measurement callback, not the sizing policy.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/PresentationSizing.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/PresentationSizing.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
if not source.startswith("import SwiftUI\n"):
    raise ValueError("Unexpected PresentationSizing platform import")
Path(sys.argv[2]).write_text("import Foundation\n" + source[len("import SwiftUI\n"):])
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    "$work/PresentationSizing.swift" "$here/PresentationProposalHostTests.swift" -o "$work/proposal"
"$work/proposal"
