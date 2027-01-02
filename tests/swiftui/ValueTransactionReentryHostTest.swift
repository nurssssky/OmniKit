import SwiftUI

private final class Token: Equatable {
    let value: Int
    var onRelease: () -> Void = {}
    init(_ value: Int) { self.value = value }
    static func == (lhs: Token, rhs: Token) -> Bool { lhs.value == rhs.value }
    deinit { onRelease() }
}

@main
struct ValueTransactionReentryHostTest {
    static func main() {
        var events: [String] = []
        func make(_ token: Token, _ label: String) -> HostContent {
            _ValueTransactionModifier(value: token) { transaction in
                transaction.changes.append(token.value)
                events.append(label)
            }.body(content: HostContent()) as! HostContent
        }

        // Initial mounting and unrelated redraws of an equal value do not
        // transform a transaction. Release all references to the original
        // view, retaining its prior value only in production History.
        var old: Token? = Token(0)
        weak var held = old
        var first: HostContent? = make(old!, "initial")
        var tx = Transaction()
        first!.fire(&tx)
        let unchanged = make(Token(0), "unchanged")
        unchanged.fire(&tx)
        precondition(events.isEmpty && tx.changes.isEmpty)
        first = nil

        let next = make(Token(1), "changed")
        let sameAgain = make(Token(1), "same")
        let reentrant = make(Token(2), "reentrant")
        var inside = Transaction()
        old!.onRelease = {
            events.append("released")
            sameAgain.fire(&inside)
            reentrant.fire(&inside)
        }
        old = nil
        precondition(held != nil)

        next.fire(&tx)
        precondition(held == nil, "obsolete prior value retained after delivery")
        precondition(tx.changes == [1] && inside.changes == [2])
        precondition(events == ["changed", "released", "reentrant"], "callback order: \(events)")
        reentrant.fire(&tx)
        precondition(tx.changes == [1], "reentrant write must remain the latest value")
        sameAgain.fire(&tx)
        precondition(tx.changes == [1, 1] && events.last == "same")
        HostStateStorage.unmount()
        print("VALUE_TRANSACTION_REENTRY_HOST_PASS initial=unchanged changed=1 reentrant=2 retained=false native_renderer=not-tested")
    }
}
