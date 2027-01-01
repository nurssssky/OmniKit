import Foundation

private final class FakeQueue {
    var jobs: [() -> Void] = []
    func enqueue(_ job: @escaping () -> Void) { jobs.append(job) }
    func drainOne() {
        precondition(!jobs.isEmpty)
        let job = jobs.removeFirst()
        job()
    }
}
private final class CapturedOwner {}

@main
struct ScrollVisibilityDeliveryTest {
    static func main() {
        let queue = FakeQueue()
        let delivery = ScrollVisibilityDelivery(schedule: queue.enqueue)
        var first: [Bool] = []
        var latest: [Bool] = []
        delivery.observe(true) { first.append($0) }
        delivery.observe(true) { latest.append($0) }
        precondition(first == [true] && latest.isEmpty)

        // The latest owner callback is used by a true asynchronous detach.
        delivery.detach { first.append($0) }
        delivery.detach { latest.append($0) }
        precondition(queue.jobs.count == 1 && first == [true] && latest.isEmpty)
        queue.drainOne()
        precondition(first == [true] && latest == [false])

        // Reinstall visible before queued detach: stale false is dropped,
        // prior true remains unchanged, and the old captured action is freed.
        delivery.observe(true) { latest.append($0) }
        var captured: CapturedOwner? = CapturedOwner()
        weak var weakCaptured = captured
        delivery.detach { [captured] visible in
            withExtendedLifetime(captured) { first.append(visible) }
        }
        captured = nil
        precondition(weakCaptured != nil)
        delivery.observe(true) { latest.append($0) }
        precondition(weakCaptured == nil)
        queue.drainOne()
        precondition(first == [true] && latest == [false, true])

        // Reinstall invisible before queued detach: one legitimate transition
        // reaches the fresh callback, never a duplicate old callback.
        delivery.detach { first.append($0) }
        delivery.observe(false) { latest.append($0) }
        delivery.observe(false) { latest.append($0) }
        queue.drainOne()
        precondition(first == [true] && latest == [false, true, false])
        delivery.detach { first.append($0) }
        precondition(queue.jobs.isEmpty)
        delivery.observe(false) { latest.append($0) } // fresh connection
        delivery.observe(true) { latest.append($0) }
        precondition(latest == [false, true, false, false, true])

        // Two detach generations separated by a reattach: the stale queued
        // operation must not consume the newer pending action.
        delivery.detach { first.append($0) }
        delivery.observe(true) { latest.append($0) }
        delivery.detach { latest.append($0) }
        precondition(queue.jobs.count == 2)
        queue.drainOne()
        precondition(latest == [false, true, false, false, true])
        queue.drainOne()
        precondition(latest == [false, true, false, false, true, false])

        // The detached view can be released before its actual false delivery.
        let departureQueue = FakeQueue()
        var departing: ScrollVisibilityDelivery? = ScrollVisibilityDelivery(schedule: departureQueue.enqueue)
        weak var weakDeparture = departing
        var departed: [Bool] = []
        departing?.observe(true) { departed.append($0) }
        departing?.detach { departed.append($0) }
        departing = nil
        precondition(departed == [true] && weakDeparture != nil)
        departureQueue.drainOne()
        precondition(departed == [true, false] && weakDeparture == nil)
        print("SCROLL_VISIBILITY_DELIVERY_PASS visible=dedup invisible=once detach=async stale=cancelled latest=used released=delivered")
    }
}
