// Test-only minimal binding/view/proxy shapes. No scroll positioning math.
@_exported import Foundation

public enum Edge: Sendable { case top, bottom, leading, trailing }
public struct UnitPoint: Equatable, Sendable {
    public let x: CGFloat
    public let y: CGFloat
    public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }
    public static let top = Self(x: 0.5, y: 0)
    public static let center = Self(x: 0.5, y: 0.5)
}
public struct Binding<Value> {
    private let get: () -> Value
    private let set: (Value) -> Void
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        self.get = get; self.set = set
    }
    public var wrappedValue: Value {
        get { get() }
        nonmutating set { set(newValue) }
    }
}
public protocol View {}
public struct HostContent: View { public init() {} }
public struct HostBackground: View {
    public let background: Any
    public init(background: Any) { self.background = background }
}
public extension View {
    func background<B: View>(_ background: B) -> HostBackground { HostBackground(background: background) }
}
public final class ScrollViewProxy {
    public private(set) var requests: [(AnyHashable, UnitPoint?)] = []
    public init() {}
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint?) { requests.append((AnyHashable(id), anchor)) }
}
public protocol HostReader {
    var hostedContent: Any { get }
    var hostedProxy: ScrollViewProxy { get }
}
public struct ScrollViewReader<Content: View>: View, HostReader {
    private let content: Content
    private let proxy: ScrollViewProxy
    public init(content: (ScrollViewProxy) -> Content) {
        proxy = ScrollViewProxy(); self.content = content(proxy)
    }
    public var hostedContent: Any { content }
    public var hostedProxy: ScrollViewProxy { proxy }
}
