import LazyClientTypes
import SwiftUI
import UIKit

private final class StateLog {
    var initializations: [Int] = []
    var reads: [Int] = []
    var binding: Binding<Int>?
    var write: ((Int) -> Void)?

    func initialValue(_ seed: Int) -> Int {
        initializations.append(seed)
        return seed
    }
}

private struct LazyRow: View {
    @LazyState private var number: Int
    let log: StateLog
    let revision: Int

    init(log: StateLog, seed: Int, revision: Int) {
        self.log = log
        self.revision = revision
        _number = LazyState(wrappedValue: log.initialValue(seed))
    }

    var body: some View {
        let _ = log.reads.append(number)
        let _ = log.binding = $number
        let _ = log.write = { number = $0 }
        Color.green.frame(width: CGFloat(number), height: CGFloat(10 + revision))
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyLazyState() {
        let log = StateLog()
        let optional = LazyState<Int?>()
        precondition(optional.wrappedValue == nil)
        let pending = LazyState(wrappedValue: log.initialValue(3))
        precondition(log.initializations.isEmpty)
        precondition(pending.wrappedValue == 3 && pending.wrappedValue == 3)
        precondition(log.initializations == [3])
        let storage = LazyState<String>.Storage.value("value")
        guard case .value(let value) = storage, value == "value" else {
            preconditionFailure("Storage.value did not round-trip")
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 90))
        let first = LazyRow(log: log, seed: 11, revision: 0).id(1)
        precondition(log.initializations == [3])
        let host = UIHostingController(rootView: first)
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        }
        flush()
        precondition(log.initializations == [3, 11] && log.reads.last == 11)
        log.binding!.wrappedValue = 23
        flush()
        precondition(log.reads.last == 23)
        host.rootView = LazyRow(log: log, seed: 41, revision: 1).id(1)
        flush()
        precondition(log.initializations == [3, 11] && log.reads.last == 23)
        log.write!(31)
        flush()
        precondition(log.reads.last == 31 && log.binding!.wrappedValue == 31)
        host.rootView = LazyRow(log: log, seed: 53, revision: 2).id(2)
        flush()
        precondition(log.initializations == [3, 11, 53] && log.reads.last == 53)
        log.write = nil
        log.binding = nil
        host.view.removeFromSuperview()
        print("SWIFTUI_LAZY_STATE_PASS initial=11 binding=23 retained=23 direct=31 recreated=53 optional=nil")
    }
}
