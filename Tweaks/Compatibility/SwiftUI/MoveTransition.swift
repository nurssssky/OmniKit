import SwiftUI

// Resolve the translation from the child's final size without imposing a
// GeometryReader's size proposal on the surrounding layout.
struct EdgeTranslation: GeometryEffect {
    let edge: Edge
    var distance: CGFloat

    var animatableData: CGFloat {
        get { distance }
        set { distance = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let x: CGFloat = edge == .leading ? -1 : (edge == .trailing ? 1 : 0)
        let y: CGFloat = edge == .top ? -1 : (edge == .bottom ? 1 : 0)
        return ProjectionTransform(CGAffineTransform(translationX: size.width * distance * x,
                                                    y: size.height * distance * y))
    }
}

public struct MoveTransition: Transition, LegacyTransitionConvertible {
    public var edge: Edge
    public init(edge: Edge) { self.edge = edge }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(EdgeTranslation(edge: edge, distance: phase.isIdentity ? 0 : 1))
    }

    var legacyTransition: AnyTransition { .move(edge: edge) }
}
