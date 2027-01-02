// Compiled on Linux together with the production ScrollInitialDelivery.swift.
// Drive the real deferred-delivery helper synchronously using an injected queue.
private final class InitialOwner {
    private let onRelease: () -> Void
    init(_ onRelease: @escaping () -> Void = {}) { self.onRelease = onRelease }
    deinit { onRelease() }
}

@main
struct ScrollInitialDeliveryTest {
    static func main() {
        var queue: [() -> Void] = []
        var deliveries: [Int] = []
        let state = ScrollInitialDelivery { queue.append($0) }

        state.appear { deliveries.append(1) }
        state.appear { deliveries.append(100) }
        precondition(queue.count == 1, "duplicate appearances must not queue another initial scroll")
        state.bindingChanged()
        queue[0]()
        precondition(deliveries.isEmpty, "changed binding cancels obsolete initial scroll")
        state.disappear()

        var boundID: Int? = 2
        state.appear {
            if let boundID { deliveries.append(boundID) }
        }
        boundID = 3
        queue[1]()
        queue[1]()
        precondition(deliveries == [3], "read latest binding, run once")
        state.appear { deliveries.append(100) }
        precondition(queue.count == 2, "repeat appearance while visible must not reposition")
        state.disappear()

        state.appear { deliveries.append(4) }
        state.disappear()
        state.appear { deliveries.append(5) }
        queue[2]()
        queue[3]()
        precondition(deliveries == [3, 5], "old appearance cannot fire into a reattached view")
        state.disappear()

        boundID = nil
        state.appear { if let boundID { deliveries.append(boundID) } }
        queue[4]()
        precondition(deliveries == [3, 5], "nil initial binding requests no scroll")

        do {
            let transient = ScrollInitialDelivery { queue.append($0) }
            transient.appear { deliveries.append(6) }
        }
        queue[5]()
        precondition(deliveries == [3, 5], "destroyed scheduler cannot deliver old request")
        // Cancelling/consuming a request must also release its captures:
        // the queued operation can remain scheduled (or be replayed by an
        // injected scheduler) well after it is known to be stale.
        var retainedQueue: [() -> Void] = []
        let retained = ScrollInitialDelivery { retainedQueue.append($0) }
        var values: [Int] = []
        var owner: InitialOwner? = InitialOwner()
        weak var weakOwner = owner
        retained.appear { [owner] in
            withExtendedLifetime(owner) { values.append(1) }
        }
        owner = nil
        precondition(weakOwner != nil, "queued initial action keeps its live capture")
        retained.bindingChanged()
        precondition(weakOwner == nil, "binding change must immediately release obsolete captures")
        retainedQueue[0]()
        precondition(values.isEmpty)
        retained.disappear()

        owner = InitialOwner()
        weakOwner = owner
        retained.appear { [owner] in
            withExtendedLifetime(owner) { values.append(2) }
        }
        owner = nil
        retainedQueue[1]()
        precondition(weakOwner == nil, "consuming the action must release captures despite retained queue job")
        retainedQueue[1]()
        precondition(values == [2])
        retained.disappear()

        // Releasing obsolete captures can synchronously re-enter the state
        // machine from deinit. Commit disappearance before doing that, and
        // do not touch the new request installed during the release.
        owner = InitialOwner {
            retained.appear { values.append(4) }
        }
        weakOwner = owner
        retained.appear { [owner] in
            withExtendedLifetime(owner) { values.append(3) }
        }
        owner = nil
        retained.disappear()
        precondition(weakOwner == nil && retainedQueue.count == 4,
                     "disappearance releases obsolete capture; reentrant appearance queues new initial action")
        retainedQueue[2]()
        retainedQueue[3]()
        precondition(values == [2, 4], "stale job cannot consume the reentrant appearance")

        retained.disappear()
        owner = InitialOwner()
        weakOwner = owner
        var transient: ScrollInitialDelivery? = ScrollInitialDelivery { retainedQueue.append($0) }
        transient!.appear { [owner] in
            withExtendedLifetime(owner) { values.append(5) }
        }
        owner = nil
        transient = nil
        precondition(weakOwner == nil, "queued weak-self job must not outlive destroyed helper's captures")
        retainedQueue[4]()
        precondition(values == [2, 4])
        print("SCROLL_INITIAL_DELIVERY_PASS latest=3 stale=cancelled reattach=5 once=true nil=none captures=released deinitReentry=preserved")
    }
}
