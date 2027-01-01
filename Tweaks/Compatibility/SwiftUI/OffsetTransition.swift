import SwiftUI

public struct OffsetTransition: Transition, LegacyTransitionConvertible {
    public var offset: CGSize

    public init(_ offset: CGSize) {
        self.offset = offset
    }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.offset(phase.isIdentity ? .zero : offset)
    }

    var legacyTransition: AnyTransition { .offset(offset) }
}
