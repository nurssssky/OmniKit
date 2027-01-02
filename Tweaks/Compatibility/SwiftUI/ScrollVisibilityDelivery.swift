import Dispatch

// A scroll marker can detach from one target and attach to another in the
// same layout refresh. Confirm an off-screen detach on the next main turn,
// unless a newer observation of this same view has already superseded it.
final class ScrollVisibilityDelivery {
    typealias Schedule = (@escaping () -> Void) -> Void

    private let schedule: Schedule
    private var last: Bool?
    private var generation: UInt = 0
    private var pendingAction: ((Bool) -> Void)?

    init(schedule: @escaping Schedule = { action in DispatchQueue.main.async(execute: action) }) {
        self.schedule = schedule
    }

    func observe(_ visible: Bool, action: (Bool) -> Void) {
        // Releasing captures may run user deinitializers that reenter
        // delivery. Keep the cancelled callback alive until the new
        // observation is committed and any current callback has run.
        let cancelled = pendingAction
        defer { withExtendedLifetime(cancelled) {} }
        generation &+= 1
        pendingAction = nil
        guard last != visible else { return }
        last = visible
        action(visible)
    }

    func detach(action: @escaping (Bool) -> Void) {
        if pendingAction != nil {
            // A repeated detach cannot enqueue another false, but if the
            // client's callback was replaced keep its most recent version.
            let replaced = pendingAction
            pendingAction = action
            withExtendedLifetime(replaced) {}
            return
        }
        guard last == true else {
            last = nil
            return
        }
        generation &+= 1
        let token = generation
        pendingAction = action
        // Hold the one-shot delivery until it runs, even if the departing
        // view releases its State. Never retain the old action after cancel.
        schedule { [self] in
            guard generation == token, let action = pendingAction else { return }
            pendingAction = nil
            last = nil
            action(false)
        }
    }
}
