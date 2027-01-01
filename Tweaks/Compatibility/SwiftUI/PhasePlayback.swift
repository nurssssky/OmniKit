import Combine
import Dispatch
import SwiftUI

// A phase's animation factory and objectWillChange subscribers can be
// reentrant. Only the current playback may publish an index or schedule the
// next phase, even when cancellation occurs inside an executing work item.
final class PhasePlayback: ObservableObject {
    typealias Schedule = (TimeInterval, @escaping () -> Void) -> () -> Void

    let objectWillChange = ObservableObjectPublisher()
    private(set) var index = 0
    private let schedule: Schedule
    private var cancelPending: (() -> Void)?
    private var generation: UInt = 0
    private var nextTicket: UInt = 0
    private var pendingTicket: UInt?

    init(schedule: @escaping Schedule = PhasePlayback.scheduleWork) {
        self.schedule = schedule
    }

    private static func scheduleWork(after delay: TimeInterval, _ callback: @escaping () -> Void) -> () -> Void {
        let work = DispatchWorkItem(block: callback)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        return { work.cancel() }
    }

    func stop() {
        generation &+= 1
        pendingTicket = nil
        let cancel = cancelPending
        cancelPending = nil
        cancel?()
    }

    func reset() {
        stop()
        let token = generation
        if index != 0 { publish(0, generation: token) }
    }

    private func publish(_ value: Int, generation token: UInt) {
        guard generation == token else { return }
        objectWillChange.send()
        guard generation == token else { return }
        index = value
    }

    func play(count: Int, repeating: Bool, animation: @escaping (Int) -> Animation?) {
        stop()
        guard count > 1 else { return }
        advance(after: 0, count: count, repeating: repeating, animation: animation, generation: generation)
    }

    private func advance(after delay: TimeInterval, count: Int, repeating: Bool,
                         animation: @escaping (Int) -> Animation?, generation token: UInt) {
        guard generation == token, delay.isFinite else { return }
        nextTicket &+= 1
        let ticket = nextTicket
        pendingTicket = ticket
        let cancel = schedule(delay) { [weak self] in
            guard let self, self.generation == token, self.pendingTicket == ticket else { return }
            self.pendingTicket = nil
            self.cancelPending = nil
            let next = (self.index + 1) % count
            let transition = animation(next)
            guard self.generation == token else { return }
            withAnimation(transition) { self.publish(next, generation: token) }
            guard self.generation == token else { return }
            // A triggered sequence returns to its first phase and rests.
            guard repeating || next != 0 else { return }
            // Keep nil or zero-duration phases observable and avoid a busy loop.
            let delay = max(1.0 / 60, transition?.estimatedDuration() ?? 0)
            self.advance(after: delay, count: count, repeating: repeating, animation: animation, generation: token)
        }
        // A scheduler may invoke a callback before it returns the cancellation
        // handle. Never install a completed or superseded job's handle.
        if generation == token && pendingTicket == ticket { cancelPending = cancel } else { cancel() }
    }

    deinit { cancelPending?() }
}
