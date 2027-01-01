import SwiftUI

public struct IdentityTransition: Transition, LegacyTransitionConvertible {
    public init() {}

    public func body(content: Content, phase: TransitionPhase) -> Content { content }
    public static let properties = TransitionProperties(hasMotion: false)
    var legacyTransition: AnyTransition { .identity }
}
