#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/Foundation/JSONDecoderConfiguration.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Plain JSON on corelibs Foundation, not a Darwin JSON5 or package test.
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -O -module-cache-path "$work/cache" \
    "$source_file" "$here/JSONConfigurationHostTest.swift" -o "$work/configured-decoder"
"$work/configured-decoder"
