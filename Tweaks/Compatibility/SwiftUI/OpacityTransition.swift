import SwiftUI

public struct OpacityTransition: Transition, LegacyTransitionConvertible {
    public init() {}

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.opacity(phase.isIdentity ? 1 : 0)
    }

    public static let properties = TransitionProperties(hasMotion: false)
    var legacyTransition: AnyTransition { .opacity }
}
