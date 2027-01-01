import Foundation

@main
struct PreferredPresentationSizeOwnershipTest {
    static func main() {
        let original = CGSize(width: 50, height: 60)
        let first = CGSize(width: 145, height: 80)
        let second = CGSize(width: 145, height: 70)
        let caller = CGSize(width: 92, height: 52)
        var owner = PreferredPresentationSizeOwnership()
        precondition(owner.assignment(current: original, desired: first) == first)
        precondition(owner.assignment(current: first, desired: first) == nil)
        precondition(owner.assignment(current: first, desired: second) == second)
        precondition(owner.restoration(current: second) == original)
        precondition(owner.restoration(current: original) == nil)

        // Exact defect: initial adapter write, external update, another
        // adapter write, then detach. Restoration must now be the caller value.
        precondition(owner.assignment(current: original, desired: first) == first)
        precondition(owner.assignment(current: caller, desired: second) == second)
        precondition(owner.restoration(current: second) == caller)

        // External write without further layout remains caller-owned.
        precondition(owner.assignment(current: original, desired: first) == first)
        precondition(owner.restoration(current: caller) == nil)
        // If a caller write already equals the desired size, no new edit is owned.
        precondition(owner.assignment(current: original, desired: first) == first)
        precondition(owner.assignment(current: caller, desired: caller) == nil)
        precondition(owner.restoration(current: caller) == nil)
        // No initial edit means there is no restoration even if layout is repeated.
        precondition(owner.assignment(current: caller, desired: caller) == nil)
        precondition(owner.restoration(current: caller) == nil)
        // Multiple external updates, retaining only the latest native baseline.
        precondition(owner.assignment(current: original, desired: first) == first)
        precondition(owner.assignment(current: caller, desired: second) == second)
        let laterCaller = CGSize(width: 61, height: 32)
        precondition(owner.assignment(current: laterCaller, desired: first) == first)
        precondition(owner.restoration(current: first) == laterCaller)
        // A nil host detach clears ownership without a write; a new host has its own baseline.
        precondition(owner.assignment(current: original, desired: first) == first)
        precondition(owner.restoration(current: nil) == nil)
        precondition(owner.assignment(current: caller, desired: second) == second)
        precondition(owner.restoration(current: second) == caller)
        print("PREFERRED_PRESENTATION_SIZE_OWNERSHIP_PASS caller_update=restored no_write=unowned external_detach=preserved repeated=owned reattach=independent")
    }
}
