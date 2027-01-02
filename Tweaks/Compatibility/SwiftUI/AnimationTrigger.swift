// Neither SDK animator includes the trigger type in its generic parameters.
// Preserve the client's Equatable implementation without requiring Hashable.
struct AnimationTrigger: Equatable {
    // Cast the invariant wrapper, not the value: Swift can downcast classes
    // and promote optionals even when the two triggers have different types.
    private struct Payload<T> { let value: T }
    private let value: Any
    private let matches: (Any) -> Bool

    init<T: Equatable>(_ trigger: T) {
        value = Payload(value: trigger)
        matches = { other in
            guard let other = other as? Payload<T> else { return false }
            return trigger == other.value
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.matches(rhs.value) }
}
