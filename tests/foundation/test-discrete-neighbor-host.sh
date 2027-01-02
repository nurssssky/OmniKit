#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir=${1:-"$here/../../Tweaks/Compatibility/Foundation"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Genuine Swift 5.8 scalar/Duration and Foundation Date implementation.
# A test-only FormatStyle declaration supplies the unavailable corelibs API.
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -use-ld=bfd \
    -module-cache-path "$work/cache" "$source_dir/DiscreteFormatStyle.swift" \
    "$here/DiscreteNeighborHostTest.swift" -o "$work/discrete-neighbor"
"$work/discrete-neighbor"

# Independently compile the extension declarations with Foundation and
# OmniKitFoundation as module owners. Check the names, not Darwin ABI.
# The existing Date aliases provide two calibration signatures.
export LC_ALL=C
swiftc_bin="${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}"
model="$here/DiscreteNeighborSymbolModel.swift"
"$swiftc_bin" -swift-version 5 -parse-as-library -enable-library-evolution \
    -module-cache-path "$work/cache" -module-name Foundation -emit-module \
    "$model" -emit-module-path "$work/Foundation.swiftmodule"
"$swiftc_bin" -swift-version 5 -parse-as-library -enable-library-evolution -O \
    -whole-module-optimization -module-cache-path "$work/cache" \
    -module-name OmniKitFoundation -I "$work" \
    -emit-object "$source_dir/DiscreteFormatStyle.swift" -o "$work/provider.o"
# The production source imports Foundation; in this declaration model the
# protocol and extensions are members of Foundation itself.
sed '/^import Foundation$/d' "$source_dir/DiscreteFormatStyle.swift" > "$work/FoundationDeclarations.swift"
"$swiftc_bin" -swift-version 5 -parse-as-library -enable-library-evolution -O \
    -whole-module-optimization -module-cache-path "$work/cache" \
    -module-name Foundation -emit-object "$model" "$work/FoundationDeclarations.swift" \
    -o "$work/foundation.o"
for module in provider foundation; do
    nm --defined-only --extern-only "$work/$module.o" | awk '{ print "_" $NF }' \
        | grep 'DiscreteFormatStyleP.*E5input[56].*_tF$' | sort > "$work/$module.names"
done
awk '/DiscreteFormatStyleP.*E5input[56]/ { print $1 }' "$source_dir/aliases.txt" \
    | sort > "$work/provider.expected"
awk '/DiscreteFormatStyleP.*E5input[56]/ { print $2 }' "$source_dir/aliases.txt" \
    | sort > "$work/foundation.expected"
grep 'DiscreteFormatStyleP.*E5input[56]' "$source_dir/exports.txt" | sort > "$work/exports.expected"
test "$(wc -l < "$work/provider.names")" -eq 8
diff -u "$work/provider.expected" "$work/provider.names"
diff -u "$work/foundation.expected" "$work/foundation.names"
diff -u "$work/foundation.expected" "$work/exports.expected"
echo "DISCRETE_NEIGHBOR_SYMBOL_NAMES_PASS model_pairs=8 darwin_linkage=not-tested"
