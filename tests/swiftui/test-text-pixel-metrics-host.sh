#!/usr/bin/env bash
# Compile the actual owner fixture's pixel metrics, without UIKit image decoding
# or claiming renderer parity. The fixture supplies deterministic RGBA bytes.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$here/TextRendererClient.swift" "$work/TextPixels.swift" <<'PY'
from pathlib import Path
import sys
src=Path(sys.argv[1]).read_text()
start="    private func hasInk(_ i: Int)"
end="\n}\n\n@MainActor\nprivate final class HostedTextProbe"
assert src.count(start)==1 and src.count(end)==1
body=src[src.index(start):src.index(end)]
Path(sys.argv[2]).write_text("struct TextPixels {\n    let width: Int\n    let height: Int\n    let rgba: [UInt8]\n"+body+"\n}\n")
PY
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -use-ld=bfd -module-cache-path "$work/cache" -parse-as-library \
    "$work/TextPixels.swift" "$here/TextPixelMetricsHostTests.swift" -o "$work/test"
"$work/test"
