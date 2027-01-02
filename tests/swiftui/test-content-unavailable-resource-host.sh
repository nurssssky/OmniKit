#!/usr/bin/env bash
# Compile both production unavailable-view sources against minimal public view
# type stand-ins and a resource forwarding spy, then a separate Swift client.
# No SDK, real localization, rendering, or app/device work.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir=${1:-"$here/../../Tweaks/Compatibility/SwiftUI"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
compiler="${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}"
"$compiler" -swift-version 5 -O -enable-library-evolution -module-cache-path "$work/cache" -module-name SwiftUI \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/ContentUnavailableHostSwiftUIStandins.swift" -o "$work/libSwiftUI.so"
"$compiler" -swift-version 5 -O -enable-library-evolution -module-cache-path "$work/cache" -module-name UnavailableHost \
    -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    -emit-module -emit-library -emit-module-path "$work/UnavailableHost.swiftmodule" \
    "$source_dir/ContentUnavailableView.swift" "$source_dir/SearchUnavailableContent.swift" -o "$work/libUnavailableHost.so"
"$compiler" -swift-version 5 -Onone -module-cache-path "$work/cache" -parse-as-library \
    -I "$work" -L "$work" -lSwiftUI -lUnavailableHost -Xlinker -rpath -Xlinker "$work" \
    "$here/ContentUnavailableResourceHostTests.swift" -o "$work/content-unavailable"
"$work/content-unavailable"

# No new resource initializer callable export or import in our provider:
# the two custom overloads must live in the separate source client. The
# existing three-builder initializer still provides the allocation.
nm -D --defined-only "$work/libUnavailableHost.so" > "$work/provider.symbols"
nm -D --undefined-only "$work/content-unavailable" > "$work/client.imports"
if grep -E 'UnavailableHost.*LocalizedStringResource' "$work/provider.symbols" "$work/client.imports"; then
    echo "Unexpected resource overload export/import" >&2
    exit 1
fi
grep -q 'UnavailableHost.*5label11description7actions.*tcfC' "$work/client.imports"
echo "CONTENT_UNAVAILABLE_RESOURCE_LINK_PASS resource=client-local builder=existing"
