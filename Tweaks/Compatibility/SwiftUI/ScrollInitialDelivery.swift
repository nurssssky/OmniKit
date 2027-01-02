import Dispatch

// Deliver the initial bound ID after the first native layout turn. A
// reference in native State survives body refreshes; a generation invalidates
// queued work on a binding change or disappearance without altering the
// existing immediate onChange scroll / animation behavior.
final class ScrollInitialDelivery {
    typealias Schedule = (@escaping () -> Void) -> Void
    private let schedule: Schedule
    private var generation: UInt = 0
    private var appeared = false
    private var pendingAction: (() -> Void)?

    init(schedule: @escaping Schedule = { action in DispatchQueue.main.async(execute: action) }) {
        self.schedule = schedule
    }

    func appear(_ action: @escaping () -> Void) {
        guard !appeared else { return }
        appeared = true
        generation &+= 1
        let token = generation
        // Own the action only while this request is pending. A queued
        // weak-self job must not extend obsolete binding/proxy lifetimes.
        pendingAction = action
        schedule { [weak self] in
            guard let self, self.appeared, self.generation == token,
                  let action = self.pendingAction else { return }
            self.generation &+= 1
            self.pendingAction = nil
            action()
        }
    }

    func bindingChanged() {
        // The native proxy receives the latest request immediately in the
        // existing onChange path instead of applying an older initial ID.
        cancelPending()
    }

    private func cancelPending() {
        // Captured owners can reenter through deinit. Invalidate and
        // release the stored reference before releasing the local copy.
        let cancelled = pendingAction
        generation &+= 1
        pendingAction = nil
        withExtendedLifetime(cancelled) {}
    }

    func disappear() {
        appeared = false
        cancelPending()
    }
}
