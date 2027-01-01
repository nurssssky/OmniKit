#!/usr/bin/env bash
# Host pure session test only; no UIKit/hardware/device.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
repo=$(cd "$here/../.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
compiler=${SWIFTC:-swiftc}
"$compiler" -parse-as-library -Onone -swift-version 5 \
    -module-cache-path "$work/cache" \
    "$repo/Tweaks/Compatibility/SwiftUI/KeyPressSequence.swift" \
    "$here/KeyPressSequenceBatchAcceptanceTest.swift" -o "$work/batch-test"
"$work/batch-test"
