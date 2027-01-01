import Combine
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

// Keep the last rendered value, even when equality suppressed delivery.
private final class History<Value> {
    var previous: Value?
}

struct TwoValueOnChange<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    @State private var history = History<Value>()

    func body(content: Content) -> some View {
        content.onReceive(Just(value)) { new in
            let previous = history.previous
            history.previous = .some(new)
            if let old = previous {
                if old != new { action(old, new) }
            } else if initial {
                action(new, new)
            }
        }
    }
}

#if OMNIKIT_SWIFTUI_PROVIDER || OMNIKIT_ONCHANGE_EXPORTS
// The carrier and the opt-in SwiftUI target share these overloads. Keeping
// these bodies with the modifier preserves its private metadata at link time.
public extension View {
    func onChange<V: Equatable>(
        of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void
    ) -> some View {
        modifier(TwoValueOnChange(value: value, initial: initial, action: action))
    }

    func onChange<V: Equatable>(
        of value: V, initial: Bool = false, _ action: @escaping () -> Void
    ) -> some View {
        modifier(TwoValueOnChange(value: value, initial: initial) { _, _ in action() })
    }
}
#endif
