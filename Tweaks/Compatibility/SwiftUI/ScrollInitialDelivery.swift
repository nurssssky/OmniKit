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

    init(schedule: @escaping Schedule = { action in DispatchQueue.main.async(execute: action) }) {
        self.schedule = schedule
    }

    func appear(_ action: @escaping () -> Void) {
        guard !appeared else { return }
        appeared = true
        generation &+= 1
        let token = generation
        schedule { [weak self] in
            guard let self, self.appeared, self.generation == token else { return }
            self.generation &+= 1
            action()
        }
    }

    func bindingChanged() {
        // The native proxy receives the latest request immediately in the
        // existing onChange path instead of applying an older initial ID.
        generation &+= 1
    }

    func disappear() {
        appeared = false
        generation &+= 1
    }
}
