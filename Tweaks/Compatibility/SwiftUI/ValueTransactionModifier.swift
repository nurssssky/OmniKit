#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

@frozen
public struct _ValueTransactionModifier<V: Equatable>: ViewModifier {
    public var value: V
    public var transform: (inout Transaction) -> Void

    @inlinable
    public init(value: V, transform: @escaping (inout Transaction) -> Void) {
        self.value = value
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content.modifier(ChangedTransaction(value: value, transform: transform))
    }
}

// The public modifier is frozen. Keep the previous value in a separate
// view identity so an unrelated redraw does not transform its transaction.
private struct ChangedTransaction<Value: Equatable>: ViewModifier {
    private final class History {
        var previous: Value
        init(_ value: Value) { previous = value }
    }

    let value: Value
    let transform: (inout Transaction) -> Void
    @State private var history: History

    init(value: Value, transform: @escaping (inout Transaction) -> Void) {
        self.value = value
        self.transform = transform
        _history = State(initialValue: History(value))
    }

    func body(content: Content) -> some View {
        content.transaction { transaction in
            let previous = history.previous
            guard previous != value else { return }
            // Releasing an Equatable reference (or a value containing a
            // reference) can run user deinitializers. Keep the prior value
            // alive until history is committed and this transform completes;
            // otherwise reentry can read an actively modified property.
            defer { withExtendedLifetime(previous) {} }
            history.previous = value
            transform(&transaction)
        }
    }
}
