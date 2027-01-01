import SwiftUI
import UIKit

private enum NumberKey: TransactionKey {
    static let defaultValue = 7
}

private enum AlternateKey: TransactionKey {
    static let defaultValue = -1
}

private enum LabelKey: TransactionKey, EnvironmentKey {
    static let defaultValue: String? = "unset"
}

private final class Token {}

private enum ReferenceKey: TransactionKey {
    static var defaultValue: Token? { nil }
}

extension SwiftUIClient {
    @MainActor
    static func verifyTransactions() {
        var transaction = Transaction(animation: .linear(duration: 0.125))
        transaction.isContinuous = true
        let baseline = transaction
        transaction[NumberKey.self] = 91
        transaction[LabelKey.self] = nil
        transaction[AlternateKey.self] = 42
        transaction.disablesAnimations = true
        precondition(transaction[NumberKey.self] == 91 && transaction[LabelKey.self] == nil)
        precondition(transaction[AlternateKey.self] == 42 && transaction.isContinuous)
        precondition(transaction.animation == baseline.animation && transaction.disablesAnimations)
        precondition(baseline[NumberKey.self] == 7 && baseline[LabelKey.self] == "unset")
        precondition(baseline[AlternateKey.self] == -1 && !baseline.disablesAnimations)

        var copy = transaction
        copy[NumberKey.self] = 12
        copy[LabelKey.self] = "copy"
        copy.isContinuous = false
        precondition(copy[NumberKey.self] == 12 && copy[LabelKey.self] == "copy")
        precondition(transaction[NumberKey.self] == 91 && transaction[LabelKey.self] == nil)
        precondition(transaction.isContinuous && !copy.isContinuous && copy[AlternateKey.self] == 42)
        precondition(LabelKey._valuesEqual("a", "a") && !LabelKey._valuesEqual("a", "b"))

        var written = 0
        let binding = Binding<Int>(get: { 0 }, set: { value, tx in
            written = value + tx[NumberKey.self]
        })
        binding.transaction(copy).wrappedValue = 5
        precondition(written == 17)

        weak var ref: Token?
        autoreleasepool {
            var local = Transaction()
            local[ReferenceKey.self] = Token()
            ref = local[ReferenceKey.self]
            precondition(ref != nil)
            let saved = local
            local[ReferenceKey.self] = nil
            precondition(local[ReferenceKey.self] == nil && saved[ReferenceKey.self] === ref)
        }
        precondition(ref == nil)

        var seen: [Int] = []
        func content(_ value: Int) -> some View {
            Color.green.frame(width: CGFloat(value), height: 7)
                .transaction { tx in seen.append(tx[NumberKey.self]) }
                .transaction { tx in
                    tx[NumberKey.self] = value
                    tx.animation = .linear(duration: 0.04)
                }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 120, height: 90))
        let host = UIHostingController(rootView: content(11))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        runFrames(for: 0.05)
        host.rootView = content(43)
        host.view.layoutIfNeeded()
        runFrames { seen.last == 43 }
        precondition(seen.last == 43, "Transactions seen: \(seen)")
        host.view.removeFromSuperview()
        var values: [Int] = []
        func keyed(_ key: Int, _ width: CGFloat) -> some View {
            Color.green.frame(width: width, height: 7)
                .transaction(value: key) { transaction in
                    values.append(key)
                    transaction.disablesAnimations = true
                }
        }
        let scoped = UIHostingController(rootView: keyed(1, 7))
        window.addSubview(scoped.view)
        scoped.view.frame = window.bounds
        scoped.view.layoutIfNeeded()
        runFrames(for: 0.04)
        for (index, key) in [1, 2, 2, 1].enumerated() {
            scoped.rootView = keyed(key, CGFloat(index + 11))
            scoped.view.setNeedsLayout()
            scoped.view.layoutIfNeeded()
            runFrames(for: 0.04)
        }
        precondition(values == [2, 1], "Transaction triggers: \(values)")
        scoped.view.removeFromSuperview()
        print("SWIFTUI_TRANSACTION_PASS keys=91,42 nil=explicit copy=12 binding=17 scope=43 lifetime=released changed=2,1")
    }
}
