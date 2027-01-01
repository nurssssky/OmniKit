import Observation
import SwiftUI

// Each concrete type gets a separate native SwiftUI slot. The empty key also
// provides a Hashable argument for the key paths used by Environment.init.
private struct ObjectSlot<Object: AnyObject>: EnvironmentKey, Hashable {
    static var defaultValue: Object? { nil }
}

extension EnvironmentValues {
    fileprivate subscript<Object: AnyObject>(optional slot: ObjectSlot<Object>) -> Object? {
        get { self[ObjectSlot<Object>.self] }
        set { self[ObjectSlot<Object>.self] = newValue }
    }

    fileprivate subscript<Object: AnyObject>(required slot: ObjectSlot<Object>) -> Object {
        guard let value = self[optional: slot] else {
            preconditionFailure("Missing environment object of type \(Object.self)")
        }
        return value
    }

    public subscript<Object: AnyObject & Observable>(objectType: Object.Type) -> Object? {
        get { self[ObjectSlot<Object>.self] }
        set { self[ObjectSlot<Object>.self] = newValue }
    }
}

public extension Environment {
    init(_ objectType: Value.Type) where Value: AnyObject & Observable {
        self.init(\EnvironmentValues.[required: ObjectSlot<Value>()])
    }

    init<Object: AnyObject & Observable>(_ objectType: Object.Type) where Value == Object? {
        self.init(\EnvironmentValues.[optional: ObjectSlot<Object>()])
    }
}

public extension View {
    func environment<Object: AnyObject & Observable>(_ object: Object?) -> some View {
        environment(\EnvironmentValues.[optional: ObjectSlot<Object>()], object)
    }
}
