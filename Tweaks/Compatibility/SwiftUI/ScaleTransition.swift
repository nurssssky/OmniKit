import SwiftUI

public struct ScaleTransition: Transition, LegacyTransitionConvertible {
    public var scale: Double
    public var anchor: UnitPoint

    public init(_ scale: Double, anchor: UnitPoint = .center) {
        self.scale = scale
        self.anchor = anchor
    }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.scaleEffect(phase.isIdentity ? 1 : CGFloat(scale), anchor: anchor)
    }

    var legacyTransition: AnyTransition { .scale(scale: CGFloat(scale), anchor: anchor) }
}
