import Foundation

// A pending idle confirmation uses the latest observation callback, not the
// closure captured when its timer was first enqueued. The owner and scrollview
// remain weak in PhaseHistory's callback. A canceled or superseded work item
// cannot deliver a second confirmation. Retain the client callback only while
// a confirmation is pending, and release it on cancellation or delivery.
@MainActor
final class ScrollPhaseIdleConfirmation {
    typealias Enqueue = @MainActor (TimeInterval, DispatchWorkItem) -> Void

    private let enqueue: Enqueue
    private var latest: (@MainActor () -> Void)?
    private var pending: DispatchWorkItem?
    private var generation: UInt = 0

    init(enqueue: @escaping Enqueue = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }) {
        self.enqueue = enqueue
    }

    var isPending: Bool { pending != nil }

    func replace(_ action: @escaping @MainActor () -> Void) {
        guard pending != nil else { return }
        let previous = latest
        latest = action
        withExtendedLifetime(previous) {}
    }

    // Keep the old callback alive across the property write. Its captures'
    // deinitializers can synchronously schedule a newer confirmation.
    private func takePending() -> (@MainActor () -> Void)? {
        let previous = latest
        generation &+= 1
        pending?.cancel()
        pending = nil
        latest = nil
        return previous
    }

    func cancel() {
        let previous = takePending()
        withExtendedLifetime(previous) {}
    }

    func schedule(_ action: @escaping @MainActor () -> Void) {
        let previous = takePending()
        // Release only after the new work item is fully registered; a
        // reentrant observation then supersedes it, not the other way round.
        defer { withExtendedLifetime(previous) {} }
        latest = action
        let token = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token, self.pending != nil else { return }
            let action = self.latest
            self.pending = nil
            self.latest = nil
            action?()
        }
        pending = work
        enqueue(0.08, work)
    }
}
