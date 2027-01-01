#!/usr/bin/env bash
# Actual defaultScrollAnchor modifier and offset limits, no UIKit renderer.
# Optional argument selects a separate baseline source checkout.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
compiler="${SWIFTC:-swiftc}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Reuse the existing minimal geometry fixture. Model only the additive
# relationship between contentInset and adjustedContentInset (safe area
# remains independent); no alignment or offset policy lives in the stand-in.
python3 - "$here/ScrollPositionEdgeHostUIKitStandins.swift" "$work/UIKit.swift" \
    "$source_dir/ScrollAttachment.swift" "$work/ScrollOffsetLimits.swift" <<'PY'
import pathlib, sys
source = pathlib.Path(sys.argv[1]).read_text()
marker = "    public var adjustedContentInset: UIEdgeInsets = .zero"
assert source.count(marker) == 1
source = source.replace(marker, marker + '''
    public var contentInset: UIEdgeInsets = .zero {
        didSet {
            adjustedContentInset.top += contentInset.top - oldValue.top
            adjustedContentInset.left += contentInset.left - oldValue.left
            adjustedContentInset.bottom += contentInset.bottom - oldValue.bottom
            adjustedContentInset.right += contentInset.right - oldValue.right
        }
    }''')
pathlib.Path(sys.argv[2]).write_text(source)
source = pathlib.Path(sys.argv[3]).read_text()
marker = 'extension UIScrollView {\n    var omniOffsetLimits: CGRect'
assert source.count(marker) == 1
start = source.index(marker)
level = 0
for index in range(source.index('{', start), len(source)):
    if source[index] == '{': level += 1
    elif source[index] == '}':
        level -= 1
        if level == 0:
            pathlib.Path(sys.argv[4]).write_text('import UIKit\n\n' + source[start:index+1] + '\n')
            break
else:
    raise SystemExit('Missing complete offset limits extension')
PY
"$compiler" -module-cache-path "$work/cache" -module-name SwiftUI -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/ScrollPositionEdgeHostSwiftUIStandins.swift" -o "$work/libSwiftUI.so"
"$compiler" -module-cache-path "$work/cache" -module-name UIKit -parse-as-library \
    -emit-module -emit-library -emit-module-path "$work/UIKit.swiftmodule" \
    "$work/UIKit.swift" -o "$work/libUIKit.so"
"$compiler" -module-cache-path "$work/cache" -I "$work" -L "$work" -lSwiftUI -lUIKit \
    -Xlinker -rpath -Xlinker "$work" -O -parse-as-library \
    "$source_dir/DefaultScrollAnchor.swift" "$work/ScrollOffsetLimits.swift" \
    "$here/DefaultScrollAnchorRoleHostTests.swift" -o "$work/DefaultScrollAnchorRoleHostTests"
"$work/DefaultScrollAnchorRoleHostTests"
