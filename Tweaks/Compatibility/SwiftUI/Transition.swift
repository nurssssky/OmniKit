import SwiftUI

protocol LegacyTransitionConvertible {
    var legacyTransition: AnyTransition { get }
}

public extension Transition {
    static var properties: TransitionProperties { TransitionProperties() }

    func _makeContentTransition(transition: inout _Transition_ContentTransition) {
        // iOS 16 only receives the view transition through AnyTransition.
    }

    func apply<V: View>(content: V, phase: TransitionPhase) -> some View {
        body(content: PlaceholderContentView(content), phase: phase)
    }

    func combined<T: Transition>(with other: T) -> some Transition {
        CombinedTransition(first: self, second: other)
    }

    func animation(_ animation: Animation?) -> some Transition {
        AnimatedTransition(base: self, animation: animation)
    }
}

private struct CombinedTransition<First: Transition, Second: Transition>: Transition, LegacyTransitionConvertible {
    let first: First
    let second: Second

    func body(content: Content, phase: TransitionPhase) -> some View {
        second.apply(content: first.apply(content: content, phase: phase), phase: phase)
    }

    static var properties: TransitionProperties {
        TransitionProperties(hasMotion: First.properties.hasMotion || Second.properties.hasMotion)
    }

    var legacyTransition: AnyTransition {
        AnyTransition(first).combined(with: AnyTransition(second))
    }
}

private struct AnimatedTransition<Base: Transition>: Transition, LegacyTransitionConvertible {
    let base: Base
    let animation: Animation?

    func body(content: Content, phase: TransitionPhase) -> some View {
        base.apply(content: content, phase: phase).animation(animation, value: phase)
    }

    static var properties: TransitionProperties { Base.properties }

    var legacyTransition: AnyTransition { AnyTransition(base).animation(animation) }
}

private struct PhaseModifier<T: Transition>: ViewModifier {
    let transition: T
    let phase: TransitionPhase

    func body(content: Content) -> some View {
        transition.apply(content: content, phase: phase)
    }
}

public extension AnyTransition {
    init<T: Transition>(_ transition: T) {
        if let native = transition as? LegacyTransitionConvertible {
            self = native.legacyTransition
        } else {
            let identity = PhaseModifier(transition: transition, phase: .identity)
            self = .asymmetric(
                insertion: .modifier(active: PhaseModifier(transition: transition, phase: .willAppear), identity: identity),
                removal: .modifier(active: PhaseModifier(transition: transition, phase: .didDisappear), identity: identity)
            )
        }
    }
}
