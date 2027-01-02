#!/usr/bin/env bash
# Drive the actual production modifier's transaction closures with a simple
# State identity stand-in. This is not a native renderer or layout test.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS or run via the Linux host suite}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/host/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/ValueTransactionHostStandins.swift" -o "$work/libSwiftUI.so"
for optimization in -Onone -O; do
    "$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI \
        -Xlinker -rpath -Xlinker "$work" "$optimization" -parse-as-library \
        "$source_dir/ValueTransactionModifier.swift" "$here/ValueTransactionReentryHostTest.swift" \
        -o "$work/ValueTransactionReentry"
    "$work/ValueTransactionReentry"
done
