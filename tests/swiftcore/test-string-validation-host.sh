#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftCore/StringValidate.swift"}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Use the actual provider source in an ordinary native Linux test. Swift
# 5.8 is required so the newer standard-library entry point is not present
# in the host runtime; the fixture also checks the target/compiler version.
# The production provider compiles as a Swift module extension, so its
# internal stdlib helper is visible there. Permit that source-level access
# for this test executable without modifying the Swift runtime.
"$compiler" -use-ld=bfd -swift-version 5 -O -Xfrontend -disable-access-control -module-cache-path "$work/cache" \
    "$source_file" "$here/StringValidationHost.swift" -o "$work/string-validation-host"
"$work/string-validation-host"
