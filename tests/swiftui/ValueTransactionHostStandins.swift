// Minimal host representation of View, a stored State identity, and a
// transaction callback. Tests explicitly drive callbacks; no rendering,
// native view lifecycle, or transaction scheduling is simulated.
public protocol View {}
public protocol ViewModifier {
    typealias Content = HostContent
    associatedtype Body: View
    func body(content: Content) -> Body
}
public struct Transaction {
    public var changes: [Int] = []
    public init() {}
}
public struct HostContent: View {
    private let transform: (inout Transaction) -> Void
    public init() { transform = { _ in } }
    private init(transform: @escaping (inout Transaction) -> Void) {
        self.transform = transform
    }
    public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> Self {
        Self(transform: transform)
    }
    public func modifier<M: ViewModifier>(_ modifier: M) -> M.Body {
        modifier.body(content: self)
    }
    public func fire(_ transaction: inout Transaction) { transform(&transaction) }
}

// One explicitly mounted identity at a time, retaining the actual production
// History reference across body refreshes.
public enum HostStateStorage {
    fileprivate static var mounted: Any?
    public static func unmount() { mounted = nil }
}
@propertyWrapper
public struct State<Value> {
    private let storage: Value
    public init(initialValue: Value) {
        self.init(wrappedValue: initialValue)
    }
    public init(wrappedValue: Value) {
        if let mounted = HostStateStorage.mounted as? Value {
            storage = mounted
        } else {
            storage = wrappedValue
            HostStateStorage.mounted = wrappedValue
        }
    }
    public var wrappedValue: Value { storage }
}
