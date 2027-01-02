import Foundation

// Equal IDs are equal across the hierarchy, even for different instances.
// No type in this fixture conforms to Hashable.
private class Token: Equatable {
    let id: Int
    init(_ id: Int) { self.id = id }
    static func == (lhs: Token, rhs: Token) -> Bool { lhs.id == rhs.id }
}
private final class ChildToken: Token {}

@main
struct AnimationTriggerEqualityHostTests {
    static func main() {
        let parent = AnimationTrigger(Token(7))
        let childValue = ChildToken(7)
        let child = AnimationTrigger(childValue)
        let upcast = AnimationTrigger(childValue as Token)
        let none = AnimationTrigger(Optional<Int>.none)
        let some = AnimationTrigger(Optional<Int>.some(0))

        let checks = [
            ("different static types, parent first", parent != child),
            ("different static types, child first", child != parent),
            ("same instance, different static types", upcast != child && child != upcast),
            ("same static type, different dynamic types", parent == upcast && upcast == parent),
            ("equal non-Hashable subclass instances", child == AnimationTrigger(ChildToken(7))),
            ("different IDs", parent != AnimationTrigger(Token(8))),
            ("equal nils", none == AnimationTrigger(Optional<Int>.none)),
            ("nil vs some", none != some && some != none),
            ("no optional promotion", some != AnimationTrigger(0) && AnimationTrigger(0) != some)
        ]
        let failures = checks.filter { !$0.1 }.map { $0.0 }
        guard failures.isEmpty else {
            print("ANIMATION_TRIGGER_EQUALITY_HOST_FAIL \(failures.joined(separator: "; "))")
            exit(1)
        }
        print("ANIMATION_TRIGGER_EQUALITY_HOST_PASS checks=\(checks.count)")
    }
}
