import SwiftUI

public extension View {
    @preconcurrency
    func onGeometryChange<Value: Equatable & Sendable>(
        for type: Value.Type,
        of transform: @escaping @Sendable (GeometryProxy) -> Value,
        action: @escaping (Value, Value) -> Void
    ) -> some View {
        background(GeometryReader { proxy in
            Color.clear
                .allowsHitTesting(false)
                .modifier(TwoValueOnChange(value: transform(proxy), initial: true, action: action))
        })
    }
}
