import SwiftUI

// Store the unevaluated initializer in a native State slot. SwiftUI 16 keeps
// that slot while a view's identity is stable. Reading a fresh slot consumes
// its thunk without publishing a state change during a body evaluation.
@propertyWrapper
public struct LazyState<Value>: DynamicProperty {
    public enum Storage {
        case thunk(() -> Value)
        case value(Value)
    }

    private final class Cell {
        var storage: Storage

        init(_ value: Storage) { storage = value }

        func materialize() -> Value {
            switch storage {
            case .thunk(let initializer):
                let value = initializer()
                storage = .value(value)
                return value
            case .value(let value):
                return value
            }
        }
    }

    @State private var cell: Cell

    public init(wrappedValue: @autoclosure @escaping () -> Value) {
        _cell = State(initialValue: Cell(.thunk(wrappedValue)))
    }

    public var wrappedValue: Value {
        get { cell.materialize() }
        nonmutating set { cell = Cell(.value(newValue)) }
    }

    public var projectedValue: Binding<Value> {
        Binding(get: { wrappedValue }, set: { value, transaction in
            $cell.transaction(transaction).wrappedValue = Cell(.value(value))
        })
    }
}

public extension LazyState where Value: ExpressibleByNilLiteral {
    init() { self.init(wrappedValue: nil) }
}
