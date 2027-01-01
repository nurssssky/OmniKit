import Foundation

// Research-only keys. A caller supplies one scope per owned navigation host
// and one namespace identity per matched transition namespace.
struct ZoomKey: Hashable {
    let scope: UUID
    let namespace: AnyHashable
    let id: AnyHashable
}

struct ZoomGeometry: Equatable {
    let start: CGRect
    let end: CGRect

    init?(start: CGRect, end: CGRect) {
        guard Self.valid(start), Self.valid(end) else { return nil }
        self.start = start
        self.end = end
    }

    private static func valid(_ rect: CGRect) -> Bool {
        !rect.isNull && !rect.isInfinite &&
            rect.origin.x.isFinite && rect.origin.y.isFinite &&
            rect.size.width.isFinite && rect.size.height.isFinite &&
            rect.size.width > 0 && rect.size.height > 0
    }

    func frame(at progress: CGFloat) -> CGRect? {
        guard progress.isFinite else { return nil }
        let t = min(1, max(0, progress))
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a * (1 - t) + b * t }
        return CGRect(x: mix(start.minX, end.minX), y: mix(start.minY, end.minY),
                      width: mix(start.width, end.width), height: mix(start.height, end.height))
    }

    var reversed: ZoomGeometry { ZoomGeometry(start: end, end: start)! }
}

// Single-threaded registry (the UIKit fixture uses it on the main thread).
// Retain neither source views nor stale source geometry; resolve at the
// moment of each push and pop. An older view's teardown must not unregister
// a newer view using the same scoped key.
final class ZoomSourceRegistry<Marker: AnyObject> {
    struct Registration: Equatable {
        fileprivate let key: ZoomKey
        fileprivate let generation: UUID
    }

    private final class Entry {
        weak var marker: Marker?
        let registration: Registration

        init(_ marker: Marker, registration: Registration) {
            self.marker = marker
            self.registration = registration
        }
    }

    private var entries: [ZoomKey: Entry] = [:]

    func register(_ marker: Marker, for key: ZoomKey) -> Registration {
        let registration = Registration(key: key, generation: UUID())
        entries[key] = Entry(marker, registration: registration)
        return registration
    }

    func unregister(_ registration: Registration) {
        guard entries[registration.key]?.registration == registration else { return }
        entries.removeValue(forKey: registration.key)
    }

    func resolve(_ key: ZoomKey, frame: (Marker) -> CGRect?) -> CGRect? {
        guard let entry = entries[key] else { return nil }
        guard let marker = entry.marker else {
            entries.removeValue(forKey: key)
            return nil
        }
        guard let rect = frame(marker), ZoomGeometry(start: rect, end: rect) != nil else { return nil }
        return rect
    }

    func geometry(for key: ZoomKey, detail: CGRect, popping: Bool,
                  frame: (Marker) -> CGRect?) -> ZoomGeometry? {
        guard let source = resolve(key, frame: frame),
              let geometry = ZoomGeometry(start: source, end: detail) else { return nil }
        return popping ? geometry.reversed : geometry
    }
}
