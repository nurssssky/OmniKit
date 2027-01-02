import Foundation

// Deterministic host test for the actual shared idle-confirmation helper.
// Uses an injected queue, no UIKit, timer sleeps or device.
@MainActor
private final class ManualPhaseScheduler {
    struct Entry {
        let delay: TimeInterval
        let work: DispatchWorkItem
    }

    private(set) var entries: [Entry] = []

    func enqueue(_ delay: TimeInterval, _ work: DispatchWorkItem) {
        precondition(delay == 0.08, "Idle debounce changed")
        entries.append(Entry(delay: delay, work: work))
    }

    func next() -> DispatchWorkItem {
        precondition(!entries.isEmpty)
        return entries.removeFirst().work
    }
}

private final class CallbackCapture {
    private let onRelease: () -> Void
    init(_ onRelease: @escaping () -> Void = {}) { self.onRelease = onRelease }
    deinit { onRelease() }
}

@main
struct ScrollPhaseIdleConfirmationHost {
    @MainActor
    static func main() {
        let scheduler = ManualPhaseScheduler()
        let confirmation = ScrollPhaseIdleConfirmation(enqueue: scheduler.enqueue)
        var events: [String] = []

        // Replacement alone does not move the already queued deadline;
        // the first queued confirmation must call the newest closure.
        confirmation.schedule { events.append("old") }
        precondition(confirmation.isPending && scheduler.entries.count == 1)
        confirmation.replace { events.append("updated") }
        precondition(confirmation.isPending && scheduler.entries.count == 1)
        scheduler.next().perform()
        precondition(events == ["updated"] && !confirmation.isPending)

        // Cancellation must be inert even if the manual scheduler calls a
        // previously handed-out work item.
        confirmation.schedule { events.append("cancelled") }
        let cancelled = scheduler.next()
        confirmation.cancel()
        precondition(!confirmation.isPending)
        cancelled.perform()
        precondition(events == ["updated"])

        // New movement supersedes the older work item, and only the active
        // deadline may confirm. The stale item must not clear current state.
        confirmation.schedule { events.append("superseded") }
        let superseded = scheduler.next()
        confirmation.schedule { events.append("current") }
        let current = scheduler.next()
        superseded.perform()
        precondition(confirmation.isPending && events == ["updated"])
        current.perform()
        precondition(!confirmation.isPending && events == ["updated", "current"])

        // The confirmation may itself cause another observation/schedule.
        confirmation.schedule { [weak confirmation] in
            events.append("reentrant")
            confirmation?.schedule { events.append("next") }
        }
        scheduler.next().perform()
        precondition(confirmation.isPending && events == ["updated", "current", "reentrant"])
        scheduler.next().perform()
        precondition(!confirmation.isPending && events == ["updated", "current", "reentrant", "next"])

        // A queued work item must not retain an owner after detachment.
        var detached: ScrollPhaseIdleConfirmation? = ScrollPhaseIdleConfirmation(enqueue: scheduler.enqueue)
        weak var weakDetached = detached
        detached?.schedule { events.append("late") }
        let late = scheduler.next()
        detached = nil
        precondition(weakDetached == nil)
        late.perform()
        precondition(events == ["updated", "current", "reentrant", "next"] && scheduler.entries.isEmpty)
        // The helper must never retain an idle callback, and must release
        // captures immediately on replacement, cancellation, and delivery.
        var idleCapture: CallbackCapture? = CallbackCapture()
        weak var weakIdleCapture = idleCapture
        confirmation.replace { [idleCapture] in withExtendedLifetime(idleCapture) {} }
        idleCapture = nil
        precondition(weakIdleCapture == nil && !confirmation.isPending)

        var oldCapture: CallbackCapture? = CallbackCapture()
        weak var weakOldCapture = oldCapture
        confirmation.schedule { [oldCapture] in withExtendedLifetime(oldCapture) {} }
        oldCapture = nil
        precondition(weakOldCapture != nil)

        var newCapture: CallbackCapture? = CallbackCapture()
        weak var weakNewCapture = newCapture
        confirmation.replace { [newCapture] in withExtendedLifetime(newCapture) {} }
        newCapture = nil
        precondition(weakOldCapture == nil && weakNewCapture != nil)
        let canceledCaptureWork = scheduler.next()
        confirmation.cancel()
        precondition(weakNewCapture == nil)
        canceledCaptureWork.perform()

        var deliveredCapture: CallbackCapture? = CallbackCapture()
        weak var weakDeliveredCapture = deliveredCapture
        confirmation.schedule { [deliveredCapture] in withExtendedLifetime(deliveredCapture) {} }
        deliveredCapture = nil
        precondition(weakDeliveredCapture != nil)
        let deliveredWork = scheduler.next()
        deliveredWork.perform()
        precondition(weakDeliveredCapture == nil && !confirmation.isPending)
        precondition(scheduler.entries.isEmpty)
        // A superseded callback may own an object whose deinit schedules a new
        // observation. Its deadline and generation must survive the outer call.
        for operation in ["cancel", "schedule", "replace"] {
            var received: [String] = []
            var captured: CallbackCapture? = CallbackCapture {
                confirmation.schedule { received.append("newest") }
            }
            weak var weakCaptured = captured
            confirmation.schedule { [captured] in
                withExtendedLifetime(captured) { received.append("obsolete") }
            }
            captured = nil
            let original = scheduler.next()
            switch operation {
            case "cancel": confirmation.cancel()
            case "schedule": confirmation.schedule { received.append("outer") }
            default: confirmation.replace { received.append("outer") }
            }
            precondition(weakCaptured == nil && confirmation.isPending)
            precondition(scheduler.entries.count == (operation == "schedule" ? 2 : 1))
            original.perform()
            while !scheduler.entries.isEmpty { scheduler.next().perform() }
            precondition(received == ["newest"] && !confirmation.isPending,
                         "capture release during \(operation) must preserve newest observation")
        }
        print("SCROLL_PHASE_IDLE_HOST_PASS debounce=0.08 replacement=fresh cancel=inert supersede=latest reentrant=ok detach=weak captures=released deinitReentry=preserved")
    }
}
