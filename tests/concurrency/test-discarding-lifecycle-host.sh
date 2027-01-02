#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/Concurrency/DiscardingTaskGroup.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Swift 5.8 predates the optional isolated and #isolation syntax. Compile
# the precise post-body/catch implementation against an ordinary native
# throwing task group. The adapter's ABI, raw group bridge, and modern
# isolation are deliberately outside this host regression.
python3 - "$source_file" "$work/Lifecycle.swift" <<'PY'
import re
import sys
from pathlib import Path
src = Path(sys.argv[1]).read_text()
start = src.index("public func omniWithThrowingDiscardingTaskGroup")
tail = src[start:]
blocks = re.findall(r"(?m)^        do \{\n(.*?)^        \}$", tail, re.S | re.M)
if len(blocks) != 1:
    raise SystemExit("throwing discarding lifecycle extraction no longer unique")
block = blocks[0]
if block.count("body(&discarding)") != 1 or block.count("discarding.cancelAll()") != 1:
    raise SystemExit("throwing discarding lifecycle mapping no longer unique")
block = block.replace("body(&discarding)", "body(&group)").replace("discarding.cancelAll()", "group.cancelAll()")
block = block.replace("(isolation: isolation)", "()")
Path(sys.argv[2]).write_text("""func hostDiscardingLifecycle<Result>(
    _ body: (inout ThrowingTaskGroup<Void, any Error>) async throws -> Result
) async throws -> Result {
    try await withThrowingTaskGroup(of: Void.self, returning: Result.self) { group in
        do {
""" + block + """        }
    }
}
""")
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    -use-ld=bfd "$work/Lifecycle.swift" "$here/DiscardingLifecycleHostTest.swift" -o "$work/lifecycle"
"$work/lifecycle"
