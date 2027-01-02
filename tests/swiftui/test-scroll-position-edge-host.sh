#!/usr/bin/env bash
# Real production typed ScrollPosition modifier and actual offset limits,
# owned geometry/attachment shapes only; no UIKit renderer/device runtime.
# Optional argument provides a separate baseline source checkout.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
compiler="${SWIFTC:-$THEOS/toolchain/linux/iphone/bin/swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for name in SwiftUI UIKit; do
    "$compiler" -module-cache-path "$work/cache" -module-name "$name" -parse-as-library \
        -emit-module -emit-library -emit-module-path "$work/$name.swiftmodule" \
        "$here/ScrollPositionEdgeHost${name}Standins.swift" -o "$work/lib$name.so"
done
# Extract the exact production extension instead of copying/reimplementing
# its geometry in the host stand-in. Fail closed if its boundary changes.
python3 - "$source_dir/ScrollAttachment.swift" "$work/ScrollOffsetLimits.swift" <<'PY'
import pathlib, sys
source = pathlib.Path(sys.argv[1]).read_text()
marker = 'extension UIScrollView {\n    var omniOffsetLimits: CGRect'
start = source.index(marker)
level = 0
for index in range(source.index('{', start), len(source)):
    if source[index] == '{': level += 1
    elif source[index] == '}':
        level -= 1
        if level == 0:
            pathlib.Path(sys.argv[2]).write_text('import UIKit\n\n' + source[start:index+1] + '\n')
            break
else:
    raise SystemExit('Missing complete offset limits extension')
PY
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI -lUIKit \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    "$here/ScrollPositionEdgeHostAttachmentStandin.swift" "$work/ScrollOffsetLimits.swift" \
    "$source_dir/ScrollPositionType.swift" "$here/ScrollPositionEdgePersistenceTest.swift" \
    -o "$work/ScrollPositionEdgePersistenceTest"
"$work/ScrollPositionEdgePersistenceTest"

# Build the same provider source as a separate module. A client importing
# this module must be able to omit each documented idType argument.
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI -lUIKit \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    -module-name ScrollPositionHostProvider -emit-library -emit-module \
    -emit-module-path "$work/ScrollPositionHostProvider.swiftmodule" \
    "$here/ScrollPositionEdgeHostAttachmentStandin.swift" "$work/ScrollOffsetLimits.swift" \
    "$source_dir/ScrollPositionType.swift" -o "$work/libScrollPositionHostProvider.so"
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" \
    -lScrollPositionHostProvider -lSwiftUI -lUIKit -Xlinker -rpath -Xlinker "$work" \
    -parse-as-library "$here/ScrollPositionDefaultsClient.swift" -o "$work/ScrollPositionDefaultsClient"
"$work/ScrollPositionDefaultsClient"
