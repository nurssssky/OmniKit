import SwiftUI

public protocol VisualEffect: Sendable, Animatable {
    static func _makeVisualEffect(
        effect: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs
}

struct AppliedEffect<Effect: VisualEffect>: ViewModifier {
    let effect: Effect

    func body(content: Content) -> some View {
        // VisualEffect only accepts one graph. Collapse a list before
        // dispatch so SwiftUI 16 never tries to evaluate a primitive body.
        _UnaryViewAdaptor(content.modifier(EffectPrimitive(effect: effect)))
    }
}

private struct EffectPrimitive<Effect: VisualEffect>: ViewModifier {
    typealias Body = Never
    let effect: Effect

    static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        Effect._makeVisualEffect(effect: modifier[\.effect], inputs: inputs, body: body)
    }
}

// A neutral value keeps the same SwiftUI subtree mounted while a geometry
// reader obtains its first measurement. Equality includes nonanimated fields.
protocol BuiltinEffect {
    static var neutral: Any? { get }
    func matches(_ other: Any) -> Bool
}

public struct EmptyVisualEffect: VisualEffect, ViewModifier, BuiltinEffect {
    public init() {}

    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }

    public func body(content: Content) -> some View { content }

    public static func _makeVisualEffect(
        effect: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        _makeView(modifier: effect, inputs: inputs, body: body)
    }

    static var neutral: Any? { Self() }
    func matches(_ other: Any) -> Bool { other is Self }
}

private protocol Operation: ViewModifier, Animatable, Equatable {
    static var identity: Self { get }
}

extension _ScaleEffect: Operation {
    fileprivate static var identity: Self { Self(scale: CGSize(width: 1, height: 1)) }
}
extension _OffsetEffect: Operation {
    fileprivate static var identity: Self { Self(offset: .zero) }
}
extension _RotationEffect: Operation {
    fileprivate static var identity: Self { Self(angle: .zero) }
}
extension _OpacityEffect: Operation {
    fileprivate static var identity: Self { Self(opacity: 1) }
}
extension _BlurEffect: Operation {
    fileprivate static var identity: Self { Self(radius: 0, opaque: false) }
}
extension _TransformEffect: Operation {
    fileprivate static var identity: Self { Self(transform: .identity) }
}
extension _ProjectionEffect: Operation {
    fileprivate static var identity: Self { Self(transform: ProjectionTransform(.identity as CGAffineTransform)) }
}

// The iOS 16 SDK predates Sendable annotations on these value-only effects.
// Operation is private and is limited to the seven scalar transforms above.
private struct EffectChain<Base: VisualEffect, Step: Operation>: VisualEffect, ViewModifier, BuiltinEffect, @unchecked Sendable {
    var base: Base
    var step: Step

    var animatableData: AnimatablePair<Base.AnimatableData, Step.AnimatableData> {
        get { .init(base.animatableData, step.animatableData) }
        set {
            base.animatableData = newValue.first
            step.animatableData = newValue.second
        }
    }

    static var neutral: Any? {
        guard let base = (Base.self as? BuiltinEffect.Type)?.neutral as? Base else { return nil }
        return Self(base: base, step: .identity)
    }

    func matches(_ other: Any) -> Bool {
        guard let other = other as? Self, step == other.step else { return false }
        return (base as? BuiltinEffect)?.matches(other.base) ?? (base.animatableData == other.base.animatableData)
    }

    func body(content: Content) -> some View {
        content.modifier(AppliedEffect(effect: base)).modifier(step)
    }

    static func _makeVisualEffect(
        effect: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        _makeView(modifier: effect, inputs: inputs, body: body)
    }
}

public extension VisualEffect {
    func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some VisualEffect {
        EffectChain(base: self, step: _ScaleEffect(scale: scale, anchor: anchor))
    }

    func scaleEffect(_ scale: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect {
        scaleEffect(CGSize(width: scale, height: scale), anchor: anchor)
    }

    func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some VisualEffect {
        scaleEffect(CGSize(width: x, height: y), anchor: anchor)
    }

    func blur(radius: CGFloat, opaque: Bool = false) -> some VisualEffect {
        EffectChain(base: self, step: _BlurEffect(radius: radius, opaque: opaque))
    }

    func offset(_ offset: CGSize) -> some VisualEffect {
        EffectChain(base: self, step: _OffsetEffect(offset: offset))
    }

    func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect {
        offset(CGSize(width: x, height: y))
    }

    func opacity(_ opacity: Double) -> some VisualEffect {
        EffectChain(base: self, step: _OpacityEffect(opacity: opacity))
    }

    func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some VisualEffect {
        EffectChain(base: self, step: _RotationEffect(angle: angle, anchor: anchor))
    }

    func transformEffect(_ transform: CGAffineTransform) -> some VisualEffect {
        EffectChain(base: self, step: _TransformEffect(transform: transform))
    }

    func transformEffect(_ transform: ProjectionTransform) -> some VisualEffect {
        EffectChain(base: self, step: _ProjectionEffect(transform: transform))
    }
}
