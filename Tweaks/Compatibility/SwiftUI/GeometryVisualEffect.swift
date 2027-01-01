import SwiftUI

private struct Measurement<Effect: VisualEffect>: Equatable {
    let effect: Effect

    static func == (lhs: Self, rhs: Self) -> Bool {
        if let effect = lhs.effect as? BuiltinEffect { return effect.matches(rhs.effect) }
        return lhs.effect.animatableData == rhs.effect.animatableData
    }
}

private struct MeasurementKey<Effect: VisualEffect>: PreferenceKey {
    static var defaultValue: Measurement<Effect>? { nil }

    static func reduce(value: inout Measurement<Effect>?, nextValue: () -> Measurement<Effect>?) {
        if let next = nextValue() { value = next }
    }
}

private struct GeometryVisualEffect<Effect: VisualEffect>: ViewModifier {
    let transform: @Sendable (EmptyVisualEffect, GeometryProxy) -> Effect
    @State private var measured: Effect?

    func body(content: Content) -> some View {
        Group {
            if let effect = measured ?? ((Effect.self as? BuiltinEffect.Type)?.neutral as? Effect) {
                content.modifier(AppliedEffect(effect: effect))
            } else {
                content
            }
        }
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: MeasurementKey<Effect>.self,
                                       value: Measurement(effect: transform(EmptyVisualEffect(), proxy)))
            }
            .onPreferenceChange(MeasurementKey<Effect>.self) { sample in
                if let sample { measured = sample.effect }
            }
            .allowsHitTesting(false)
        )
    }
}

public extension View {
    func visualEffect<V: VisualEffect>(
        _ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> V
    ) -> some View {
        modifier(GeometryVisualEffect(transform: effect))
    }
}
