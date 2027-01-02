import SwiftUI

// Only an explicit old/new callback spy, not the production observation
// history. Asserts GeometryChange's existing initialization flag is kept.
struct TwoValueOnChange<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    func deliver(previous: Self) {
        precondition(initial && previous.initial)
        action(previous.value, value)
    }
}
