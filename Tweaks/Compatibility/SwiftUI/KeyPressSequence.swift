// Recognition of one admitted keyboard press may overlap another. Keep a
// physical-key session until its final release/cancellation rather than
// terminating the entire recognizer on the first ended member.
enum KeyPressTransition: Equatable {
    case unchanged, began, changed, ended, failed, cancelled
}

struct KeyPressSequence<Key: Hashable> {
    private var held: Set<Key> = []

    mutating func begin(_ keys: Set<Key>) {
        held.formUnion(keys)
    }

    func contains(_ key: Key) -> Bool { held.contains(key) }

    func activity(handled: Bool, recognizing: Bool) -> KeyPressTransition {
        guard handled, !held.isEmpty else { return .unchanged }
        return recognizing ? .changed : .began
    }

    mutating func end(_ keys: Set<Key>, handled: Bool, recognizing: Bool) -> KeyPressTransition {
        guard !held.isDisjoint(with: keys) else { return .unchanged }
        held.subtract(keys)
        if held.isEmpty { return handled || recognizing ? .ended : .failed }
        return activity(handled: handled, recognizing: recognizing)
    }

    mutating func cancel(_ keys: Set<Key>, recognizing: Bool) -> KeyPressTransition {
        guard !held.isDisjoint(with: keys) else { return .unchanged }
        held.subtract(keys)
        guard held.isEmpty else { return .unchanged }
        return recognizing ? .cancelled : .failed
    }

    mutating func reset() { held.removeAll(keepingCapacity: true) }
}
