#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/Foundation"
parser=${1:-"$source_dir/URLParser.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Compile the actual parser and both legacy-Foundation wrappers. The test
# only uses local URI strings, and its test-only IDNA bridge traps if called.
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$parser" "$source_dir/URLInit.swift" "$source_dir/URLComponentsInit.swift" \
    "$here/URLPortRepairHostTest.swift" -o "$work/url-port-host"
"$work/url-port-host"
