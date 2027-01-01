#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Separate Linux host libraries from the same existing source. This is a
# value behavior test, not an execution of the Mach-O package providers.
"$compiler" -module-cache-path "$work/cache" -module-name OmniKitRangeSetTypes -parse-as-library \
    -enable-library-evolution -emit-module -emit-library -emit-module-path "$work/OmniKitRangeSetTypes.swiftmodule" \
    "$source_dir/SwiftCore/RangeSet.swift" -o "$work/libOmniKitRangeSetTypes.so"
"$compiler" -module-cache-path "$work/cache" -module-name OmniKitTextSelectionTypes -parse-as-library \
    -enable-library-evolution -I "$work" -L "$work" -lOmniKitRangeSetTypes \
    -Xlinker -rpath -Xlinker "$work" -emit-module -emit-library \
    -emit-module-path "$work/OmniKitTextSelectionTypes.swiftmodule" \
    "$source_dir/SwiftUI/TextSelection/TextSelection.swift" -o "$work/libOmniKitTextSelectionTypes.so"
for client in TextSelectionValueClient RangeSetPropertyClient; do
    "$compiler" -module-cache-path "$work/cache" -parse-as-library -I "$work" -L "$work" \
        -lOmniKitRangeSetTypes -lOmniKitTextSelectionTypes -Xlinker -rpath -Xlinker "$work" -O \
        "$here/$client.swift" -o "$work/$client"
    "$work/$client"
done
