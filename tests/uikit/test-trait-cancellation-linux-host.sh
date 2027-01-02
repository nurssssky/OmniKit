#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/UIKit/TraitRegistration.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Include only owner storage, cancellation identity and removal declarations.
# Never compile swizzles/notification hooks in the stand-in model.
python3 - "$src" "$here/TraitRegistrationCancellationHostTests.swift" "$work/Test.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = "private final class OmniTraitChangeRegistration:"
end = "private func equal<T: Equatable>"
assert source.count(start) == source.count(end) == 1
Path(sys.argv[3]).write_text(Path(sys.argv[2]).read_text() + "\n" + source[source.index(start):source.index(end)])
PY
ulimit -c 0
for mode in -Onone -O; do
    "${OMNIKIT_HOST_SWIFTC:-swiftc}" "$mode" -use-ld=bfd -module-cache-path "$work/cache" -parse-as-library \
        "$work/Test.swift" -o "$work/test"
    "$work/test"
done
