import ObjectiveC
import SwiftUI

public protocol TransactionKey {
    associatedtype Value
    static var defaultValue: Value { get }
    static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool
}

public extension TransactionKey {
    static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { false }
}

public extension TransactionKey where Value: Equatable {
    static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { lhs == rhs }
}

public extension TransactionKey where Self: EnvironmentKey, Value: Equatable {
    static func _valuesEqual(_ lhs: Value, _ rhs: Value) -> Bool { lhs == rhs }
}

// On 16, Transaction is a persistent tree. A native property write produces
// a new head, leaving existing copies and their values intact. Attach only to
// a freshly created head. No offsets, process-wide value cache or forged nodes.
private var entryKey: UInt8 = 0

private final class TransactionEntry<Key: TransactionKey> {
    let value: Key.Value
    init(_ value: Key.Value) { self.value = value }
}

private extension Transaction {
    var entryHead: AnyObject? {
        guard let node = Mirror(reflecting: self).descendant("plist", "elements", 0),
              Mirror(reflecting: node).displayStyle == .class else { return nil }
        return node as AnyObject
    }

    func entry<Key: TransactionKey>(for key: Key.Type) -> TransactionEntry<Key>? {
        guard let head = entryHead else { return nil }
        var pending = [head]
        while let node = pending.popLast() {
            if let entry = objc_getAssociatedObject(node, &entryKey) as? TransactionEntry<Key> {
                return entry
            }
            guard let base = Mirror(reflecting: node).superclassMirror else { continue }
            // Native writes preserve the previous list in 'after'. A merged
            // transaction may also contain a higher-priority 'before' branch.
            for link in ["after", "before"] {
                if let child = base.descendant(link, 0), Mirror(reflecting: child).displayStyle == .class {
                    pending.append(child as AnyObject)
                }
            }
        }
        return nil
    }
}

public extension Transaction {
    subscript<K: TransactionKey>(key: K.Type) -> K.Value {
        get {
            guard let entry = entry(for: key) else { return K.defaultValue }
            return entry.value
        }
        set {
            if let old = entry(for: key), K._valuesEqual(old.value, newValue) { return }
            let previous = entryHead
            let continuous = isContinuous
            var copy = self
            copy.isContinuous = continuous
            if copy.entryHead === previous {
                // Some SwiftUI releases elide an unchanged native value.
                copy.isContinuous = !continuous
                copy.isContinuous = continuous
            }
            guard let head = copy.entryHead, head !== previous else { return }
            objc_setAssociatedObject(head, &entryKey, TransactionEntry<K>(newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            self = copy
        }
    }
}
