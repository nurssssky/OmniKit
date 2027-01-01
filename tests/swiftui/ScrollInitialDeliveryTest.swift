// Compiled on Linux together with the production ScrollInitialDelivery.swift.
// Drive the real deferred-delivery helper synchronously using an injected queue.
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
        print("SCROLL_INITIAL_DELIVERY_PASS latest=3 stale=cancelled reattach=5 once=true nil=none")
    }
}
