// Neither SDK animator includes the trigger type in its generic parameters.
// Preserve the client's Equatable implementation without requiring Hashable.
struct AnimationTrigger: Equatable {
    private let value: Any
    private let matches: (Any) -> Bool

    init<T: Equatable>(_ trigger: T) {
        value = trigger
        matches = { other in
            guard let other = other as? T else { return false }
            return trigger == other
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.matches(rhs.value) }
}
