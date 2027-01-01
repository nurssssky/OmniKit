import SwiftUI

public protocol CustomHoverEffect {
    associatedtype Body: CustomHoverEffect
    typealias Content = EmptyHoverEffect
    func body(content: Content) -> Body
    static func _makeCustomHoverEffect(
        effect: _GraphValue<Self>, inputs: _CustomHoverEffectInputs,
        body: @escaping (_CustomHoverEffectInputs) -> _CustomHoverEffectOutputs
    ) -> _CustomHoverEffectOutputs
}

public struct _CustomHoverEffectInputs {
    fileprivate var native: _GraphValue<NativeHover>
}

public struct _CustomHoverEffectOutputs {
    fileprivate let view: _ViewOutputs
}

public extension CustomHoverEffect {
    private var child: Body { body(content: EmptyHoverEffect()) }

    static func _makeCustomHoverEffect(
        effect: _GraphValue<Self>, inputs: _CustomHoverEffectInputs,
        body: @escaping (_CustomHoverEffectInputs) -> _CustomHoverEffectOutputs
    ) -> _CustomHoverEffectOutputs {
        guard Body.self != Never.self else { return body(inputs) }
        return Body._makeCustomHoverEffect(effect: effect[\.child], inputs: inputs, body: body)
    }
}

public extension CustomHoverEffect where Body == Never {
    func body(content: Content) -> Never { preconditionFailure("Primitive hover effects have no body") }
}

extension Never: CustomHoverEffect {}

public struct EmptyHoverEffect: CustomHoverEffect {
    public typealias Body = Never
    public init() {}

    public static func _makeCustomHoverEffect(
        effect: _GraphValue<Self>, inputs: _CustomHoverEffectInputs,
        body: @escaping (_CustomHoverEffectInputs) -> _CustomHoverEffectOutputs
    ) -> _CustomHoverEffectOutputs {
        body(inputs)
    }
}

extension HoverEffect: CustomHoverEffect {
    public typealias Body = Never
    private var native: NativeHover { NativeHover(effect: self) }

    public init<E: CustomHoverEffect>(_ effect: E) {
        if let native = effect as? HoverEffect {
            self = native
        } else if E.Body.self == Never.self {
            self = .automatic
        } else {
            self.init(effect.body(content: EmptyHoverEffect()))
        }
    }

    public static func _makeCustomHoverEffect(
        effect: _GraphValue<Self>, inputs: _CustomHoverEffectInputs,
        body: @escaping (_CustomHoverEffectInputs) -> _CustomHoverEffectOutputs
    ) -> _CustomHoverEffectOutputs {
        body(_CustomHoverEffectInputs(native: effect[\.native]))
    }
}

public struct AutomaticHoverEffect: CustomHoverEffect {
    public init() {}
    public func body(content: Content) -> some CustomHoverEffect { HoverEffect.automatic }
}

public struct HighlightHoverEffect: CustomHoverEffect {
    public init() {}
    public func body(content: Content) -> some CustomHoverEffect { HoverEffect.highlight }
}

public struct LiftHoverEffect: CustomHoverEffect {
    public init() {}
    public func body(content: Content) -> some CustomHoverEffect { HoverEffect.lift }
}

public extension CustomHoverEffect where Self == AutomaticHoverEffect {
    static var automatic: Self { Self() }
}

public extension CustomHoverEffect where Self == HighlightHoverEffect {
    static var highlight: Self { Self() }
}

public extension CustomHoverEffect where Self == LiftHoverEffect {
    static var lift: Self { Self() }
}

private struct NativeHover: ViewModifier {
    let effect: HoverEffect?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let effect {
            content.hoverEffect(effect)
        } else {
            content
        }
    }
}

private struct HoverPrimitive<Effect: CustomHoverEffect>: ViewModifier {
    let effect: Effect
    typealias Body = Never
    var identity: NativeHover { NativeHover(effect: nil) }

    static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let start = _CustomHoverEffectInputs(native: modifier[\.identity])
        return Effect._makeCustomHoverEffect(effect: modifier[\.effect], inputs: start) { resolved in
            _CustomHoverEffectOutputs(view: NativeHover._makeView(modifier: resolved.native, inputs: inputs, body: body))
        }.view
    }
}

public extension View {
    @ViewBuilder
    func hoverEffect<T: CustomHoverEffect>(_ effect: T = .automatic, isEnabled: Bool = true) -> some View {
        if isEnabled {
            _UnaryViewAdaptor(modifier(HoverPrimitive(effect: effect)))
        } else {
            self
        }
    }
}
