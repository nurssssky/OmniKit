// A forwarding-only model. A fixture explicitly supplies two geometry
// samples; this does not implement SwiftUI layout, timing or preferences.
public struct GeometryProxy {
    public let width: Int
    public init(width: Int) { self.width = width }
}

public protocol View {
    func deliver(previous: Self)
}
public extension View {
    func deliver(previous: Self) {}
    func allowsHitTesting(_ enabled: Bool) -> Self { self }
    func modifier<M: ViewModifier>(_ modifier: M) -> Applied<Self, M> {
        Applied(view: self, modifier: modifier)
    }
    func background<B: View>(_ background: B) -> Background<Self, B> {
        Background(view: self, background: background)
    }
}

public protocol ViewModifier {
    func deliver(previous: Self)
}

public struct Applied<V: View, M: ViewModifier>: View {
    let view: V
    let modifier: M
    public func deliver(previous: Self) {
        modifier.deliver(previous: previous.modifier)
    }
}

public struct Background<V: View, B: View>: View {
    let view: V
    let background: B
    public func deliver(previous: Self) {
        background.deliver(previous: previous.background)
    }
}

public struct GeometryReader<Content: View>: View {
    let content: (GeometryProxy) -> Content
    public init(content: @escaping (GeometryProxy) -> Content) {
        self.content = content
    }
    public func deliver(previous: Self) {
        let old = previous.content(GeometryProxy(width: 3))
        let new = content(GeometryProxy(width: 17))
        new.deliver(previous: old)
    }
}

public struct Color: View {
    public static var clear: Self { Self() }
    public init() {}
}
