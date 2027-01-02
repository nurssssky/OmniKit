#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Use existing geometry-only stand-ins, then build the provider and an
# independent client linked against its public module interface. No UIKit,
# device, or native scroll-renderer behavior is claimed.
build -module-name SwiftUI -parse-as-library -emit-module -emit-library \
    -emit-module-path "$work/SwiftUI.swiftmodule" "$here/ViewAlignedAxisHostStandins.swift" -o "$work/libSwiftUI.so"
build -module-name OmniKitScrollTargetTypes -parse-as-library -enable-library-evolution \
    -emit-module -emit-library -emit-module-path "$work/OmniKitScrollTargetTypes.swiftmodule" \
    -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    "$src/ScrollTargetBehavior.swift" "$src/ViewAlignedScrollTargetBehavior.swift" \
    "$src/PagingScrollTargetBehavior.swift" "$here/ScrollTargetFactoryHostSupport.swift" \
    -o "$work/libOmniKitScrollTargetTypes.so"
build -parse-as-library -O -I "$work" -L "$work" -lSwiftUI -lOmniKitScrollTargetTypes \
    -Xlinker -rpath -Xlinker "$work" "$here/ScrollTargetFactoryHostClient.swift" -o "$work/test"
"$work/test"
