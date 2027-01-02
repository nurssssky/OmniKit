#!/usr/bin/env bash
# Independent Linux client of the owner source's resilient Symbols module.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc=${OMNIKIT_HOST_SWIFTC:-swiftc}
"$swiftc" -use-ld=bfd -module-cache-path "$work/cache" -module-name Symbols -swift-version 5 \
    -enable-library-evolution -emit-module -emit-module-path "$work/Symbols.swiftmodule" -emit-library \
    "$here/../../Tweaks/Compatibility/Symbols/Symbols.swift" -o "$work/libSymbols.so"
"$swiftc" -use-ld=bfd -module-cache-path "$work/cache" -O -I "$work" -L "$work" -lSymbols \
    -Xlinker -rpath -Xlinker "$work" "$here/SymbolsReplacementHost.swift" -o "$work/test"
"$work/test"
