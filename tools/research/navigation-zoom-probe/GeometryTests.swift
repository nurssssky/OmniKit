import Foundation

private final class Marker {
    var frame: CGRect?
    init(_ frame: CGRect) { self.frame = frame }
}

@main
struct GeometryTests {
    static func main() {
        let registry = ZoomSourceRegistry<Marker>()
        let scope = UUID()
        let otherScope = UUID()
        let first = ZoomKey(scope: scope, namespace: "one", id: 1)
        let second = ZoomKey(scope: scope, namespace: "two", id: 1)
        let third = ZoomKey(scope: otherScope, namespace: "one", id: 1)
        let absent = ZoomKey(scope: scope, namespace: "one", id: 2)
        let detail = CGRect(x: 0, y: 0, width: 300, height: 600)
        let a = Marker(CGRect(x: 20, y: 30, width: 100, height: 80))
        let b = Marker(CGRect(x: 150, y: 120, width: 120, height: 90))
        let c = Marker(CGRect(x: 31, y: 41, width: 50, height: 60))
        let aToken = registry.register(a, for: first)
        let bToken = registry.register(b, for: second)
        let cToken = registry.register(c, for: third)
        let frame: (Marker) -> CGRect? = { $0.frame }

        let push = registry.geometry(for: first, detail: detail, popping: false, frame: frame)!
        precondition(push.start == a.frame && push.end == detail)
        precondition(push.frame(at: 0.5) == CGRect(x: 10, y: 15, width: 200, height: 340))
        precondition(push.frame(at: -1) == a.frame && push.frame(at: 2) == detail)
        precondition(push.frame(at: .nan) == nil)
        precondition(registry.geometry(for: second, detail: detail, popping: false, frame: frame)?.start == b.frame)
        precondition(registry.geometry(for: third, detail: detail, popping: false, frame: frame)?.start == c.frame)
        precondition(registry.geometry(for: absent, detail: detail, popping: false, frame: frame) == nil)

        // Simulate source recycling/re-layout while the detail is pushed.
        // Old teardown must not remove the replacement. Pop must re-resolve
        // geometry, not replay the cached original push frame.
        let replacement = Marker(CGRect(x: 44, y: 211, width: 121, height: 61))
        let replacementToken = registry.register(replacement, for: first)
        registry.unregister(aToken)
        let pop = registry.geometry(for: first, detail: detail, popping: true, frame: frame)!
        precondition(pop.start == detail && pop.end == replacement.frame && pop.end != push.start)
        precondition(pop.frame(at: 0.5) == CGRect(x: 22, y: 105.5, width: 210.5, height: 330.5))
        replacement.frame = nil // offscreen/not available; never reuse stale geometry
        precondition(registry.geometry(for: first, detail: detail, popping: true, frame: frame) == nil)
        replacement.frame = .zero
        precondition(registry.geometry(for: first, detail: detail, popping: true, frame: frame) == nil)
        replacement.frame = CGRect(x: 10, y: 10, width: 90, height: 40)
        precondition(registry.geometry(for: first, detail: detail, popping: true, frame: frame)?.end == replacement.frame)
        registry.unregister(replacementToken)
        precondition(registry.resolve(first, frame: frame) == nil)
        precondition(registry.resolve(second, frame: frame) == b.frame)
        precondition(registry.resolve(third, frame: frame) == c.frame)
        registry.unregister(bToken)
        registry.unregister(cToken)

        var temporary: Marker? = Marker(CGRect(x: 1, y: 2, width: 30, height: 40))
        weak var weakMarker = temporary
        _ = registry.register(temporary!, for: first)
        temporary = nil
        precondition(weakMarker == nil && registry.resolve(first, frame: frame) == nil)
        precondition(ZoomGeometry(start: .infinite, end: detail) == nil)
        precondition(ZoomGeometry(start: .zero, end: detail) == nil)
        print("NAVIGATION_ZOOM_GEOMETRY_PASS interpolation=midpoint push=matched pop=fresh namespace=isolated scope=isolated stale=removed weak=released")
    }
}
