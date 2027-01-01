import SwiftUI

public struct PushTransition: Transition, LegacyTransitionConvertible {
    public var edge: Edge
    public init(edge: Edge) { self.edge = edge }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(EdgeTranslation(edge: edge, distance: -CGFloat(phase.value)))
            .opacity(phase.isIdentity ? 1 : 0)
    }

    var legacyTransition: AnyTransition { .push(from: edge) }
}
