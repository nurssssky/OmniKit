#!/usr/bin/env bash
# Deterministic host test of the actual production helper; no UIKit/device.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
repo=$(cd "$here/../.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
compiler=${SWIFTC:-swiftc}
"$compiler" -parse-as-library -Onone -swift-version 5 \
    -module-cache-path "$work/module-cache" \
    "$repo/Tweaks/Compatibility/SwiftUI/ScrollPhaseIdleConfirmation.swift" \
    "$here/ScrollPhaseIdleConfirmationHost.swift" -o "$work/ScrollPhaseIdleConfirmationHost"
"$work/ScrollPhaseIdleConfirmationHost"
