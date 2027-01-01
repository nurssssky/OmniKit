#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
"$THEOS/toolchain/linux/host/bin/swiftc" -module-cache-path "$work/cache" \
    -D OMNIKIT_SWIFTUI_PROVIDER \
    "$root/Tweaks/Compatibility/SwiftUI/NavigationItemPresentationBinding.swift" \
    "$here/NavigationItemBindingHostTest.swift" -o "$work/navigation-binding-test"
"$work/navigation-binding-test"
