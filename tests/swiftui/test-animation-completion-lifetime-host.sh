#!/usr/bin/env bash
# Test the production completion overload's success/error control flow and
# capture lifetime on the real Linux main dispatch queue. No iOS renderer.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS or run via the Linux host suite}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/host/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/AnimationMathHostStandins.swift" -o "$work/libSwiftUI.so"
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    "$source_dir/AnimationCompletion.swift" "$here/AnimationCompletionLifetimeHostTest.swift" \
    -o "$work/CompletionLifetime"
"$work/CompletionLifetime"
