#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir=${1:-"$here/../../Tweaks/Compatibility/Foundation"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$source_dir/URLParser.swift" "$source_dir/URLInit.swift" "$source_dir/URLComponentsInit.swift" \
    "$here/URLEmptySchemeHostTest.swift" -o "$work/url-empty-scheme-host"
"$work/url-empty-scheme-host"
