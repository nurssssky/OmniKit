#!/usr/bin/env bash
# Real TargetState and behavior context, with geometry-only stand-ins on Linux.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
for module in SwiftUI UIKit; do
    case "$module" in
        SwiftUI) shapes=ViewAlignedAxisHostStandins.swift ;;
        UIKit) shapes=ScrollPositionEdgeHostUIKitStandins.swift ;;
    esac
    build -module-name "$module" -parse-as-library -emit-module -emit-library \
        -emit-module-path "$work/$module.swiftmodule" "$here/$shapes" -o "$work/lib$module.so"
done
# Compile the unchanged private delivery code in the same file as its witness,
# excluding the unrelated SwiftUI mounting adapter. Reuse real offset-limit math.
python3 - "$src" "$here" "$work" <<'PY'
from pathlib import Path
import sys
src, tests, work = map(Path, sys.argv[1:])
delivery, boundary, _ = (src / "ScrollTargetAttachment.swift").read_text().partition(
    "private struct TargetBehaviorModifier<"
)
if not boundary or "private struct TargetState {" not in delivery:
    raise SystemExit("Scroll target delivery source boundary changed")
source = (src / "ScrollAttachment.swift").read_text()
start = source.index("extension UIScrollView {\n    var omniOffsetLimits: CGRect")
limits = source[start:].strip()
if limits.count("{") != 2 or not limits.endswith("}"):
    raise SystemExit("Scroll offset limits source boundary changed")
(work / "Main.swift").write_text(delivery + "\n" + limits + "\n" +
                                (tests / "ScrollTargetContainerHostTest.swift").read_text())
PY
build -I "$work" -L "$work" -lSwiftUI -lUIKit -Xlinker -rpath -Xlinker "$work" \
    -parse-as-library -O "$src/ScrollTargetBehavior.swift" "$src/PagingScrollTargetBehavior.swift" \
    "$work/Main.swift" -o "$work/test"
"$work/test"
