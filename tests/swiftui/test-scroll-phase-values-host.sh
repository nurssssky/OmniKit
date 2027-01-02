#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "${1:-$here/../..}")
src="$repo/Tweaks/Compatibility/SwiftUI"
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Reuse existing geometry-only stand-ins; these additions are just the API
# shapes the phase source needs to compile. No actual gesture is simulated.
cat > "$work/EdgeInsets.swift" <<'SWIFT'
import Foundation
public struct EdgeInsets: Equatable, Sendable {
    public var top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat
    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing
    }
}
SWIFT
cat > "$work/PhaseShapes.swift" <<'SWIFT'
import Foundation
public struct CGVector {
    public let dx: CGFloat, dy: CGFloat
    public init(dx: CGFloat, dy: CGFloat) { self.dx = dx; self.dy = dy }
}
public struct HostPanShape {
    public func velocity(in view: UIScrollView) -> CGPoint { .zero }
}
public extension UIScrollView {
    var isTracking: Bool { false }
    var panGestureRecognizer: HostPanShape { HostPanShape() }
}
SWIFT
cat > "$work/HostPhase.swift" <<'SWIFT'
import SwiftUI
import UIKit
@MainActor public func hostPhaseObserver(_ action: @escaping (ScrollPhase, ScrollPhase) -> Void) -> @MainActor (UIScrollView) -> Void {
    let view = HostContent().onScrollPhaseChange(action)
    let owner = ((view as! HostBackground).background as! HostAttachment).owner()
    return { owner.observe($0) }
}
@MainActor public func hostPhaseObserver(_ action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) -> @MainActor (UIScrollView) -> Void {
    let view = HostContent().onScrollPhaseChange(action)
    let owner = ((view as! HostBackground).background as! HostAttachment).owner()
    return { owner.observe($0) }
}
SWIFT
build -module-name SwiftUI -parse-as-library -emit-module -emit-library -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$here/ScrollPositionEdgeHostSwiftUIStandins.swift" "$work/EdgeInsets.swift" -o "$work/libSwiftUI.so"
build -module-name UIKit -parse-as-library -emit-module -emit-library -emit-module-path "$work/UIKit.swiftmodule" \
    "$here/ScrollPositionEdgeHostUIKitStandins.swift" "$work/PhaseShapes.swift" -o "$work/libUIKit.so"
build -module-name OmniKitScrollPhaseTypes -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -emit-module-path "$work/OmniKitScrollPhaseTypes.swiftmodule" -I "$work" -L "$work" -lSwiftUI -lUIKit \
    -Xlinker -rpath -Xlinker "$work" "$src/ScrollPhase.swift" "$src/ScrollGeometry.swift" "$src/ScrollPhaseIdleConfirmation.swift" \
    "$here/ScrollPositionEdgeHostAttachmentStandin.swift" "$work/HostPhase.swift" -o "$work/libOmniKitScrollPhaseTypes.so"
build -parse-as-library -O -I "$work" -L "$work" -lSwiftUI -lUIKit -lOmniKitScrollPhaseTypes \
    -Xlinker -rpath -Xlinker "$work" "$here/ScrollPhaseValuesHostClient.swift" -o "$work/test"
"$work/test"
