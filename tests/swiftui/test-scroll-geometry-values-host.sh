#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Reuse the repository's existing geometry-only host scaffolding. Add just
# the missing EdgeInsets value and a bridge to the internal sample/closure.
cat > "$work/EdgeInsets.swift" <<'SWIFT'
import Foundation
public struct EdgeInsets: Equatable, Sendable {
    public var top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat
    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing
    }
}
SWIFT
cat > "$work/HostGeometry.swift" <<'SWIFT'
import SwiftUI
import UIKit
@MainActor public func hostScrollGeometry(_ scroll: UIScrollView) -> ScrollGeometry { ScrollGeometry(scroll) }
@MainActor public func hostGeometryObserver<T: Equatable>(_ transform: @escaping (ScrollGeometry) -> T,
    _ action: @escaping (T, T) -> Void) -> @MainActor (UIScrollView) -> Void {
    let view = HostContent().onScrollGeometryChange(for: T.self, of: transform, action: action)
    let attachment = (view as! HostBackground).background as! HostAttachment
    let owner = attachment.owner()
    return { owner.observe($0) }
}
SWIFT
build -module-name SwiftUI -parse-as-library -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/ScrollPositionEdgeHostSwiftUIStandins.swift" "$work/EdgeInsets.swift" -o "$work/libSwiftUI.so"
build -module-name UIKit -parse-as-library -emit-module -emit-library -emit-module-path "$work/UIKit.swiftmodule" \
    "$here/ScrollPositionEdgeHostUIKitStandins.swift" -o "$work/libUIKit.so"
build -module-name OmniKitScrollGeometryTypes -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -emit-module-path "$work/OmniKitScrollGeometryTypes.swiftmodule" -I "$work" -L "$work" -lSwiftUI -lUIKit \
    -Xlinker -rpath -Xlinker "$work" "$src/ScrollGeometry.swift" "$here/ScrollPositionEdgeHostAttachmentStandin.swift" \
    "$work/HostGeometry.swift" -o "$work/libOmniKitScrollGeometryTypes.so"
build -parse-as-library -O -I "$work" -L "$work" -lSwiftUI -lUIKit -lOmniKitScrollGeometryTypes \
    -Xlinker -rpath -Xlinker "$work" "$here/ScrollGeometryValueHostClient.swift" -o "$work/test"
"$work/test"
