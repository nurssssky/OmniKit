import Foundation

// Only owner-associated storage and the opaque registration token's protocol
// are modeled here. The production RegistrationList and unregister helper
// are compiled unchanged beside this fixture; no UIKit delivery is modeled.
protocol UITraitChangeRegistration: AnyObject {}
protocol UITraitDefinition {}
typealias UITrait = any UITraitDefinition.Type
class UITraitCollection {}
private final class Owner {
    var associated: Any?
}
private enum AssociationPolicy {
    case OBJC_ASSOCIATION_RETAIN_NONATOMIC
}
private func objc_getAssociatedObject(_ object: AnyObject, _ key: UnsafeRawPointer) -> Any? {
    (object as! Owner).associated
}
private func objc_setAssociatedObject(_ object: AnyObject, _ key: UnsafeRawPointer,
                                      _ value: Any?, _ policy: AssociationPolicy) {
    (object as! Owner).associated = value
}

private final class OnRelease {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    deinit { action() }
}

@main
struct TraitRegistrationCancellationHostTests {
    static func main() {
        let owner = Owner()
        let list = registrationList(for: owner)
        let first = OmniTraitChangeRegistration()
        let second = OmniTraitChangeRegistration()
        let third = OmniTraitChangeRegistration()
        let late = OmniTraitChangeRegistration()
        var released = 0
        var stateFailures = 0
        func add(_ token: OmniTraitChangeRegistration, _ releasedAction: @escaping () -> Void) {
            let capture = OnRelease(releasedAction)
            list.items.append(RegistrationEntry(token: token, traits: []) { _, _ in
                withExtendedLifetime(capture) {}
            })
        }
        // Destruction of captures can synchronously unregister another token
        // or register a new one. User callbacks must see committed removal.
        add(first) {
            released += 1
            if list.items.contains(where: { $0.token === first }) { stateFailures += 1 }
            unregister(second, on: owner)
            list.items.append(RegistrationEntry(token: late, traits: []) { _, _ in })
        }
        add(second) {
            released += 1
            if list.items.contains(where: { $0.token === second }) { stateFailures += 1 }
            unregister(first, on: owner)
        }
        add(third) { released += 1 }
        unregister(first, on: owner)
        precondition(released == 2 && stateFailures == 0)
        precondition(list.items.map(\.token) == [third, late])
        unregister(first, on: owner)
        unregister(second, on: owner)
        precondition(released == 2 && list.items.count == 2)
        unregister(third, on: owner)
        precondition(released == 3 && list.items.count == 1 && list.items[0].token === late)
        unregister(late, on: owner)
        precondition(list.items.isEmpty && released == 3)
        print("TRAIT_REGISTRATION_CANCELLATION_PASS releases=3 reentrant-unregister=2 reentrant-register=1 survivors=preserved")
    }
}
