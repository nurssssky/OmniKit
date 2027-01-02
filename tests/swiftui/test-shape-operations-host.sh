#!/usr/bin/env bash
# Test actual shape + path forwarding in a separate resilient provider.
# Only the iOS package's existing allowlisted provider names may be imported.
# Mock graphics records calls rather than claiming native geometry or pixels.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
compiler=${OMNIKIT_HOST_SWIFTC:-swiftc}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
build -module-name CoreGraphics -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -emit-module-path "$work/CoreGraphics.swiftmodule" "$here/ShapeOperationsHostGraphics.swift" -o "$work/libCoreGraphics.so"
build -module-name SwiftUI -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -I "$work" -L "$work" -lCoreGraphics -Xlinker -rpath -Xlinker "$work" \
    -emit-module-path "$work/SwiftUI.swiftmodule" "$here/ShapeOperationsHostInputs.swift" -o "$work/libSwiftUI.so"
{ echo '{ global:'; sed -e 's/^_//' -e 's/$/;/' "$src/exports.txt"; echo 'local: *; };'; } > "$work/exports.map"
build -module-name OmniKitShapeProvider -Xfrontend -module-abi-name -Xfrontend SwiftUI \
    -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -emit-module-path "$work/OmniKitShapeProvider.swiftmodule" -I "$work" -L "$work" -lSwiftUI -lCoreGraphics \
    -Xlinker -rpath -Xlinker "$work" -Xlinker "--version-script=$work/exports.map" \
    "$src/ShapeOperations.swift" "$src/PathOperations.swift" -o "$work/libOmniKitShapeProvider.so"
for opt in -O -Onone; do
    build "$opt" -parse-as-library -I "$work" -L "$work" -lSwiftUI -lCoreGraphics -lOmniKitShapeProvider \
        -Xlinker -rpath -Xlinker "$work" "$here/ShapeOperationsHostClient.swift" -o "$work/client"
    "$work/client"
done
