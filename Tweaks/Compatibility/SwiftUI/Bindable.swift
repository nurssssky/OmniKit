#if !OMNIKIT_SWIFTUI_PROVIDER
import Observation
import SwiftUI
#endif

@dynamicMemberLookup
@propertyWrapper
public struct Bindable<Value> {
    public var wrappedValue: Value

    public var projectedValue: Bindable<Value> {
        self
    }

    public init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }
}

public extension Bindable where Value: AnyObject & Observable {
    init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }

    init(_ wrappedValue: Value) {
        self.init(wrappedValue: wrappedValue)
    }

    init(projectedValue: Bindable<Value>) {
        self = projectedValue
    }
}

public extension Bindable where Value: AnyObject {
    subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding(
            get: { self.wrappedValue[keyPath: keyPath] },
            set: { self.wrappedValue[keyPath: keyPath] = $0 }
        )
    }
}
