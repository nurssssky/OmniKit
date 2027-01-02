import SwiftUI

public extension View {
    // The single-value overload is client-emitted, including for iOS 16.
    // Forward to the existing adapter rather than adding a runtime export
    // or a second history/geometry observer.
    @_alwaysEmitIntoClient
    @preconcurrency
    func onGeometryChange<Value: Equatable & Sendable>(
        for type: Value.Type,
        of transform: @escaping @Sendable (GeometryProxy) -> Value,
        action: @escaping (Value) -> Void
    ) -> some View {
        onGeometryChange(for: type, of: transform) { _, new in action(new) }
    }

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
