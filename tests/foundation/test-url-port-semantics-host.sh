#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir=${1:-"$here/../../Tweaks/Compatibility/Foundation"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Genuine legacy Foundation URL and URLComponents, local value fixtures.
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -use-ld=bfd \
    -module-cache-path "$work/cache" "$source_dir/URLParser.swift" \
    "$source_dir/URLInit.swift" "$source_dir/URLComponentsInit.swift" \
    "$here/URLPortSemanticsHostTest.swift" -o "$work/url-port-semantics"
"$work/url-port-semantics"
