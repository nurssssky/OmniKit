#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
compiler=${OMNIKIT_HOST_SWIFTC:-swiftc}
build() { "$compiler" -swift-version 5 -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
build -enable-library-evolution -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/GeometryChangeHostStandins.swift" -o "$work/libSwiftUI.so"
build -enable-library-evolution -module-name BackportHost -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/BackportHost.swiftmodule" \
    -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    "$src/GeometryChange.swift" "$here/GeometryChangeHostSupport.swift" -o "$work/libBackportHost.so"
build -Onone -parse-as-library -I "$work" -L "$work" -lSwiftUI -lBackportHost \
    -Xlinker -rpath -Xlinker "$work" "$here/GeometryChangeHostClient.swift" -o "$work/test"
"$work/test"
nm -D --defined-only "$work/libBackportHost.so" | awk '{print $NF}' > "$work/exports"
nm -D --undefined-only "$work/test" | awk '{print $NF}' > "$work/imports"
# The compiler may emit metadata for the opaque single-value return on
# the provider. It must not be a callable export or a client import. The
# strict package allowlist excludes that metadata, so test the same shape
# by relinking the Linux fixture with only the preexisting callable pair.
grep 'onGeometryChange' "$work/exports" | grep 'qd___qd__tctSQRd__lF' > "$work/allowed"
test "$(wc -l < "$work/allowed")" = 2
grep 'onGeometryChange' "$work/imports" | sort > "$work/used"
sort "$work/allowed" | diff -u - "$work/used"
if grep 'onGeometryChange' "$work/exports" | grep -v -E 'qd___qd__tctSQRd__lF|qd__ctSQRd__lFQOMQ$'; then
    echo 'Unexpected callable geometry overload export' >&2
    exit 1
fi
{
    echo '{ global:'
    sed 's/$/;/' "$work/allowed"
    echo 'local: *; };'
} > "$work/exports.map"
build -enable-library-evolution -module-name BackportHost -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/BackportHost.swiftmodule" \
    -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    -Xlinker "--version-script=$work/exports.map" \
    "$src/GeometryChange.swift" "$here/GeometryChangeHostSupport.swift" -o "$work/libBackportHost.so"
nm -D --defined-only "$work/libBackportHost.so" | awk '{print $NF}' | sort | diff -u "$work/used" -
# Rebuild the independent client against the strict exports, then exercise it.
build -Onone -parse-as-library -I "$work" -L "$work" -lSwiftUI -lBackportHost \
    -Xlinker -rpath -Xlinker "$work" "$here/GeometryChangeHostClient.swift" -o "$work/test"
"$work/test"
# Ensure the preexisting Mach-O callable and descriptor are in the package
# allowlist. Linux verifies source-client emission, not Darwin ABI.
grep -Fxq '_$s7SwiftUI4ViewPAAE16onGeometryChange3for2of6actionQrqd__m_qd__AA0E5ProxyVcyqd___qd__tctSQRd__lF' "$src/exports.txt"
grep -Fxq '_$s7SwiftUI4ViewPAAE16onGeometryChange3for2of6actionQrqd__m_qd__AA0E5ProxyVcyqd___qd__tctSQRd__lFQOMQ' "$src/exports.txt"
echo 'GEOMETRY_CHANGE_LINK_PASS one-value=client-local existing-two-value=imported'
