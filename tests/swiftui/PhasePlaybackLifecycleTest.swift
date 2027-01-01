import Foundation
import Combine
import SwiftUI

private final class FakeQueue {
    struct Job {
        let delay: TimeInterval
        let callback: () -> Void
    }
    var jobs: [Job] = []
    var cancelled: [Int] = []
    var synchronousFirst = false

    func schedule(_ delay: TimeInterval, _ callback: @escaping () -> Void) -> () -> Void {
        let id = jobs.count
        jobs.append(Job(delay: delay, callback: callback))
        if synchronousFirst && id == 0 { callback() }
        return { [weak self] in self?.cancelled.append(id) }
    }

    // Deliberately allow invoking cancelled/completed closures to prove
    // the provider's own generation and per-job ticket checks.
    func run(_ index: Int) { jobs[index].callback() }
}

@main
struct PhasePlaybackLifecycleTest {
    static func main() {
        // Preserve the existing triggered full sequence and delay floor.
        let queue = FakeQueue()
        let play = PhasePlayback(schedule: queue.schedule)
        var requested: [Int] = []
        play.play(count: 3, repeating: false) { next in
            requested.append(next)
            if next == 1 { return .linear(duration: 0.125) }
            return nil
        }
        precondition(play.index == 0 && queue.jobs.count == 1 && queue.jobs[0].delay == 0)
        queue.run(0)
        precondition(play.index == 1 && queue.jobs.count == 2 && queue.jobs[1].delay == 0.125)
        queue.run(0) // Completed ticket cannot fire twice in the same generation.
        precondition(requested == [1] && queue.jobs.count == 2)
        queue.run(1)
        precondition(play.index == 2 && abs(queue.jobs[2].delay - 1.0 / 60) < 1e-12)
        queue.run(2)
        precondition(play.index == 0 && requested == [1, 2, 0] && queue.jobs.count == 3)
        queue.run(2)
        precondition(requested == [1, 2, 0])

        // The repeating sequence loops; stop preserves displayed phase and
        // invalidates pending work while reset restores the first phase.
        play.play(count: 2, repeating: true) { requested.append($0); return nil }
        queue.run(3)
        queue.run(4)
        queue.run(5)
        precondition(play.index == 1 && requested == [1, 2, 0, 1, 0, 1])
        play.stop()
        precondition(queue.cancelled == [6])
        queue.run(6)
        precondition(play.index == 1 && requested.count == 6)
        play.reset()
        precondition(play.index == 0)
        play.play(count: 0, repeating: true) { _ in preconditionFailure("empty") }
        play.play(count: 1, repeating: false) { _ in preconditionFailure("one phase") }
        precondition(queue.jobs.count == 7)

        // Pending replacement before old work starts and cancellation within
        // the old animation factory must not mutate/publish the new playback.
        let reQueue = FakeQueue()
        let re = PhasePlayback(schedule: reQueue.schedule)
        var old: [Int] = []
        var fresh: [Int] = []
        re.play(count: 3, repeating: true) { old.append($0); return nil }
        re.play(count: 3, repeating: true) { [weak re] next in
            old.append(next)
            re?.play(count: 2, repeating: false) { fresh.append($0); return nil }
            return nil
        }
        precondition(reQueue.cancelled == [0])
        reQueue.run(0)
        precondition(old.isEmpty)
        reQueue.run(1)
        precondition(re.index == 0 && old == [1] && reQueue.jobs.count == 3)
        reQueue.run(2)
        precondition(re.index == 1 && fresh == [1] && reQueue.jobs.count == 4)
        reQueue.run(3)
        precondition(re.index == 0 && fresh == [1, 0] && reQueue.jobs.count == 4)

        re.play(count: 3, repeating: true) { [weak re] next in
            re?.stop()
            return nil
        }
        reQueue.run(4)
        precondition(re.index == 0 && reQueue.jobs.count == 5)
        re.play(count: 3, repeating: true) { [weak re] next in
            if next == 2 { re?.reset() }
            return nil
        }
        reQueue.run(5)
        precondition(re.index == 1)
        reQueue.run(6)
        precondition(re.index == 0 && reQueue.jobs.count == 7)

        // Combine sends before assigning state. A synchronous observer can
        // stop or replace the current sequence even at its terminal tick.
        let observerQueue = FakeQueue()
        let observed = PhasePlayback(schedule: observerQueue.schedule)
        var replace = false
        var stop = false
        var replacements: [Int] = []
        let subscriber = observed.objectWillChange.sink { _ in
            if replace {
                replace = false
                observed.play(count: 3, repeating: false) { replacements.append($0); return nil }
            }
            if stop {
                stop = false
                observed.stop()
            }
        }
        defer { subscriber.cancel() }
        observed.play(count: 2, repeating: false) { _ in nil }
        observerQueue.run(0)
        precondition(observed.index == 1)
        replace = true
        observerQueue.run(1) // Old terminal transition must not publish zero.
        precondition(observed.index == 1 && observerQueue.jobs.count == 3)
        observerQueue.run(2)
        precondition(observed.index == 2 && replacements == [2])
        stop = true
        observerQueue.run(3)
        precondition(observed.index == 2 && replacements == [2, 0] && observerQueue.jobs.count == 4)
        observed.reset()
        precondition(observed.index == 0)

        // If a schedule function invokes before returning its cancellation
        // handle, the completed job must not overwrite the next job's handle.
        let sync = FakeQueue()
        sync.synchronousFirst = true
        let synced = PhasePlayback(schedule: sync.schedule)
        synced.play(count: 2, repeating: true) { _ in nil }
        precondition(synced.index == 1 && sync.cancelled == [0] && sync.jobs.count == 2)
        synced.stop()
        precondition(sync.cancelled == [0, 1])
        sync.run(1)
        precondition(synced.index == 1)

        // Queue storage must not retain an already-detached owner.
        let detachedQueue = FakeQueue()
        var detached: PhasePlayback? = PhasePlayback(schedule: detachedQueue.schedule)
        weak var weakDetached = detached
        var detachedRequests = 0
        detached?.play(count: 2, repeating: true) { _ in detachedRequests += 1; return nil }
        detached = nil
        precondition(weakDetached == nil && detachedQueue.cancelled == [0])
        detachedQueue.run(0)
        precondition(detachedRequests == 0)
        print("PHASE_PLAYBACK_LIFECYCLE_PASS cycle=preserved repeat=preserved timing=preserved stale=ignored closure=protected publisher=protected reset=cleared detached=weak")
    }
}
