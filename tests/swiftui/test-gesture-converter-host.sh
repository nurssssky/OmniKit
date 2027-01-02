#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
compiler=${OMNIKIT_HOST_SWIFTC:-swiftc}
build() { "$compiler" -swift-version 5 -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Compile intact production declarations with forwarding-only stand-ins.
# Exclude UIViewRepresentable, environment and the SwiftUI renderer.
python3 - "$src" "$work/GestureConverters.swift" <<'PY'
from pathlib import Path
import sys
src = Path(sys.argv[1])
coord = (src / "CoordinateSpaceProtocol.swift").read_text()
gesture = (src / "GestureCoordinateSpace.swift").read_text()
def declaration(text, start, end=None):
    assert text.count(start) == 1
    if end is None:
        return text[text.index(start):]
    assert text.count(end) == 1
    return text[text.index(start):text.index(end)]
Path(sys.argv[2]).write_text("import Foundation\n" +
    declaration(coord, "public protocol CoordinateSpaceProtocol", "public extension GeometryProxy") +
    declaration(gesture, "final class GestureSpace {", "private struct GestureSpaceNames:") +
    declaration(gesture, "public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter"))
PY
provider() {
    build -enable-library-evolution -module-name GestureConverterHost -parse-as-library \
        -emit-module -emit-library -emit-module-path "$work/GestureConverterHost.swiftmodule" \
        "$work/GestureConverters.swift" "$here/GestureConverterHostStandins.swift" \
        "$@" -o "$work/libGestureConverterHost.so"
}
client() {
    build -Onone -parse-as-library -I "$work" -L "$work" -lGestureConverterHost \
        -Xlinker -rpath -Xlinker "$work" "$here/GestureConverterHostClient.swift" -o "$work/test"
    "$work/test"
}
provider
client
# Only optional property metadata (never a callable) may be emitted by the
# unrestricted host library. Remove that new metadata from a strict host
# export list and confirm the independent client still links and executes.
nm -D --defined-only "$work/libGestureConverterHost.so" | awk '{print $NF}' > "$work/exports"
nm -D --undefined-only "$work/test" | awk '{print $NF}' > "$work/imports"
localNames='local(Location|Translation|Velocity)'
if grep -E "$localNames" "$work/imports" || grep -E "$localNames" "$work/exports" | grep -v 'vpMV$'; then
    echo 'Unexpected callable local accessor external symbol' >&2
    exit 1
fi
for method in location translation velocity; do
    grep -Eq "${method}2in" "$work/imports"
done
grep '^\$s' "$work/exports" | grep -v -E "$localNames" | sort > "$work/allowed"
{
    echo '{ global:'
    sed 's/$/;/' "$work/allowed"
    echo 'local: *; };'
} > "$work/export.map"
provider -Xlinker "--version-script=$work/export.map"
nm -D --defined-only "$work/libGestureConverterHost.so" | awk '{print $NF}' | sort | diff -u "$work/allowed" -
client
# Existing package names required by the local-coordinate forwarding.
for symbol in \
    '_$s7SwiftUI56UIGestureRecognizerRepresentableCoordinateSpaceConverterV8location2inSo7CGPointVx_tAA0fG8ProtocolRzlF' \
    '_$s7SwiftUI56UIGestureRecognizerRepresentableCoordinateSpaceConverterV11translation2inSo7CGPointVSgx_tAA0fG8ProtocolRzlF' \
    '_$s7SwiftUI56UIGestureRecognizerRepresentableCoordinateSpaceConverterV8velocity2inSo7CGPointVSgx_tAA0fG8ProtocolRzlF' \
    '_$s7SwiftUI23CoordinateSpaceProtocolPA2A05LocalcD0VRszrlE5localAEvgZ' \
    '_$s7SwiftUI20LocalCoordinateSpaceVAA0dE8ProtocolAAWP' \
    '_$s7SwiftUI20LocalCoordinateSpaceVMa'; do
    grep -Fxq "$symbol" "$src/exports.txt"
done
echo 'GESTURE_CONVERTER_LINK_PASS local=client-local existing-methods=imported'
