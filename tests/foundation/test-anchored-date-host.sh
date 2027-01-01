#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir=${1:-"$here/../../Tweaks/Compatibility/Foundation"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Genuine corelibs Date math, with test-only declarations for Darwin-only types.
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -use-ld=bfd \
    -module-cache-path "$work/cache" "$source_dir/DiscreteFormatStyle.swift" \
    "$source_dir/AnchoredRelativeFormatStyle.swift" "$here/AnchoredDateHostTest.swift" \
    -o "$work/anchored-date"
"$work/anchored-date"
