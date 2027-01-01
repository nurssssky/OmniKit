import SwiftUI

public protocol ContainerValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public struct ContainerValues {
    private var storage: [ObjectIdentifier: Any] = [:]

    public subscript<Key: ContainerValueKey>(key: Key.Type) -> Key.Value {
        get {
            guard let stored = storage[ObjectIdentifier(key)] else { return Key.defaultValue }
            return stored as! Key.Value
        }
        set { storage[ObjectIdentifier(key)] = newValue as Any }
    }
}

struct ContainerValuesTrait: _ViewTraitKey {
    static var defaultValue: ContainerValues { ContainerValues() }
}

// The iOS 18 client constructs this modifier inline. Preserve both fields
// and their order, including for nontrivial and optional payloads.
@frozen
public struct _ContainerValueWritingModifier<Value>: ViewModifier {
    public var keyPath: WritableKeyPath<ContainerValues, Value>
    public var value: Value

    public func body(content: Content) -> some View {
        _VariadicView.Tree(WriteValues(keyPath: keyPath, value: value)) { content }
    }

    private struct WriteValues: _VariadicView.MultiViewRoot {
        let keyPath: WritableKeyPath<ContainerValues, Value>
        let value: Value

        func body(children: _VariadicView.Children) -> some View {
            if children.count == 1 {
                children[0]._trait(ContainerValuesTrait.self, updatedValues(of: children[0]))
            } else {
                ForEach(children) { child in
                    child._trait(ContainerValuesTrait.self, updatedValues(of: child))
                }
            }
        }

        private func updatedValues(of child: _VariadicView.Children.Element) -> ContainerValues {
            var values = child[ContainerValuesTrait.self]
            values[keyPath: keyPath] = value
            return values
        }
    }
}
