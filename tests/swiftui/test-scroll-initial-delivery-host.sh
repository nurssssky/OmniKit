#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$compiler" -module-cache-path "$work/cache" -O \
    "$here/../../Tweaks/Compatibility/SwiftUI/ScrollInitialDelivery.swift" \
    "$here/ScrollInitialDeliveryTest.swift" -o "$work/scroll-initial-delivery-test"
"$work/scroll-initial-delivery-test"
