// Host-only stand-ins for the documented Binding getter, two setter overloads
// and transaction-copy API. The actual production helper is compiled below.
// The separate SDK fixture uses native SwiftUI Binding and is not run here.
struct Transaction: Equatable {
    var token = 0
    var disablesAnimations = false
}

struct Binding<Value> {
    private var currentTransaction = Transaction()
    private let get: () -> Value
    private let set: (Value, Transaction) -> Void

    init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        self.get = get
        self.set = { value, _ in set(value) }
    }

    init(get: @escaping () -> Value, set: @escaping (Value, Transaction) -> Void) {
        self.get = get
        self.set = set
    }

    var wrappedValue: Value {
        get { get() }
        nonmutating set { set(newValue, currentTransaction) }
    }

    func transaction(_ transaction: Transaction) -> Self {
        var copy = self
        copy.currentTransaction = transaction
        return copy
    }
}

@main
struct NavigationItemBindingHostTest {
    static func main() {
        var selected: Int? = 7
        var received: [Transaction] = []
        let source = Binding<Int?>(get: { selected }, set: { value, transaction in
            selected = value
            received.append(transaction)
        })
        let tagged = Transaction(token: 42, disablesAnimations: true)
        // Negative control: original body with transaction-blind setter and
        // unconditional nil still reproduces both flaws under the API model.
        let old = Binding<Bool>(get: { source.wrappedValue != nil },
                                set: { if !$0 { source.wrappedValue = nil } })
        old.transaction(tagged).wrappedValue = false
        old.transaction(tagged).wrappedValue = false
        precondition(selected == nil && received == [Transaction(), Transaction()])
        print("NAVIGATION_ITEM_OLD_MODEL lost_transaction=true redundant_nil=2")

        received.removeAll()
        selected = 7
        let presented = navigationItemPresentationBinding(source)
        precondition(presented.wrappedValue)
        presented.transaction(tagged).wrappedValue = true
        precondition(selected == 7 && received.isEmpty)
        selected = 8
        precondition(presented.wrappedValue) // caller-driven replacement still present
        presented.transaction(tagged).wrappedValue = false
        precondition(selected == nil && received == [tagged] && !presented.wrappedValue)
        presented.transaction(tagged).wrappedValue = false
        presented.transaction(tagged).wrappedValue = true
        precondition(selected == nil && received == [tagged])
        selected = 9
        precondition(presented.wrappedValue)
        let second = Transaction(token: 99, disablesAnimations: false)
        presented.transaction(second).wrappedValue = false
        precondition(received == [tagged, second] && selected == nil)
        print("NAVIGATION_ITEM_BINDING_HOST_PASS forwarded=2 redundant_nil=0 true_noop=2 replacement=preserved")
    }
}
