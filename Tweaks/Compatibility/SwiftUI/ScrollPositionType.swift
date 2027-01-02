import SwiftUI
import UIKit

public struct ScrollPosition: Equatable, Sendable {
    private let idType: ObjectIdentifier
    public private(set) var edge: Edge?
    public private(set) var viewID: (any Hashable & Sendable)?
    public private(set) var x: CGFloat?
    public private(set) var y: CGFloat?
    fileprivate var anchor: UnitPoint?
    public var isPositionedByUser = false {
        didSet {
            if isPositionedByUser { reset() }
        }
    }

    public var point: CGPoint? {
        guard x != nil || y != nil else { return nil }
        return CGPoint(x: x ?? 0, y: y ?? 0)
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self) {
        self.idType = ObjectIdentifier(idType)
    }

    public init<ID: Hashable & Sendable>(id: ID, anchor: UnitPoint? = nil) {
        self.init(idType: ID.self)
        scrollTo(id: id, anchor: anchor)
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self, edge: Edge) {
        self.init(idType: idType)
        self.edge = edge
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self, point: CGPoint) {
        self.init(idType: idType, x: point.x, y: point.y)
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self, x: CGFloat, y: CGFloat) {
        self.init(idType: idType)
        self.x = x
        self.y = y
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self, x: CGFloat) {
        self.init(idType: idType)
        self.x = x
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self, y: CGFloat) {
        self.init(idType: idType)
        self.y = y
    }

    public func viewID<ID: Hashable & Sendable>(type: ID.Type) -> ID? {
        viewID as? ID
    }

    private mutating func reset() {
        x = nil
        y = nil
        edge = nil
        viewID = nil
        anchor = nil
    }

    public mutating func scrollTo<ID: Hashable & Sendable>(id: ID, anchor: UnitPoint? = nil) {
        reset()
        isPositionedByUser = false
        self.viewID = id
        self.anchor = anchor
    }

    public mutating func scrollTo(edge: Edge) {
        reset()
        isPositionedByUser = false
        self.edge = edge
    }

    public mutating func scrollTo(point: CGPoint) {
        scrollTo(x: point.x, y: point.y)
    }

    public mutating func scrollTo(x: CGFloat, y: CGFloat) {
        reset()
        isPositionedByUser = false
        self.x = x
        self.y = y
    }

    public mutating func scrollTo(x: CGFloat) {
        reset()
        isPositionedByUser = false
        self.x = x
    }

    public mutating func scrollTo(y: CGFloat) {
        reset()
        isPositionedByUser = false
        self.y = y
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.idType == rhs.idType && lhs.edge == rhs.edge && lhs.anchor == rhs.anchor &&
        lhs.isPositionedByUser == rhs.isPositionedByUser && lhs.x == rhs.x && lhs.y == rhs.y &&
        equalIDs(lhs.viewID, rhs.viewID)
    }

    private static func equalIDs(_ lhs: (any Hashable & Sendable)?,
                                 _ rhs: (any Hashable & Sendable)?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case let (lhs?, rhs?):
            // AnyHashable merges equal numeric values of different types.
            // Unlike that erasure, viewID and viewID(type:) expose the actual
            // ID type, so a change of type is a new position request.
            return ObjectIdentifier(type(of: lhs)) == ObjectIdentifier(type(of: rhs))
                && AnyHashable(lhs) == AnyHashable(rhs)
        default:
            return false
        }
    }

    @MainActor
    fileprivate func edgeOffset(_ edge: Edge, in scroll: UIScrollView) -> CGPoint {
        let limits = scroll.omniOffsetLimits
        let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        var offset = scroll.contentOffset
        switch edge {
        case .top: offset.y = limits.minY
        case .bottom: offset.y = limits.maxY
        case .leading: offset.x = rtl ? limits.maxX : limits.minX
        case .trailing: offset.x = rtl ? limits.minX : limits.maxX
        }
        return offset
    }

    @MainActor
    fileprivate func apply(to scroll: UIScrollView, proxy: ScrollViewProxy, defaultAnchor: UnitPoint?) {
        guard !isPositionedByUser else { return }
        if let viewID {
            proxy.scrollTo(viewID, anchor: anchor ?? defaultAnchor)
            return
        }
        var offset = scroll.contentOffset
        if let edge {
            offset = edgeOffset(edge, in: scroll)
        } else {
            let limits = scroll.omniOffsetLimits
            if let x { offset.x = min(limits.maxX, max(limits.minX, x)) }
            if let y { offset.y = min(limits.maxY, max(limits.minY, y)) }
        }
        if offset != scroll.contentOffset { scroll.setContentOffset(offset, animated: false) }
    }
}

// Only edge requests are persistent across geometry changes. Concrete
// offsets and IDs retain the existing command-on-binding-change behavior.
private struct ScrollPositionDelivery {
    private struct EdgeGeometry: Equatable {
        let contentSize: CGSize
        let viewportSize: CGSize
        let limits: CGRect
        let rightToLeft: Bool
    }

    private var previous: ScrollPosition?
    private var edgeGeometry: EdgeGeometry?

    mutating func userPosition(_ position: ScrollPosition) {
        previous = position
        edgeGeometry = nil
    }

    @MainActor
    func hasUserDeceleration(_ position: ScrollPosition, in scroll: UIScrollView) -> Bool {
        guard scroll.isDecelerating, previous == position, let edge = position.edge else { return false }
        // A newly requested edge, or an already satisfied edge, is not a
        // divergent user position merely because UIKit is decelerating.
        return position.edgeOffset(edge, in: scroll) != scroll.contentOffset
    }

    @MainActor
    mutating func shouldApply(_ position: ScrollPosition, to scroll: UIScrollView) -> Bool {
        guard scroll.contentSize != .zero else {
            // An edge can become meaningful again after temporarily empty
            // content, even when the next nonempty geometry equals the old.
            if position.edge != nil { edgeGeometry = nil }
            return false
        }
        let geometry = position.edge.map { _ in
            EdgeGeometry(contentSize: scroll.contentSize, viewportSize: scroll.bounds.size,
                         limits: scroll.omniOffsetLimits,
                         rightToLeft: scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        }
        let changed = previous != position || (geometry != nil && edgeGeometry != geometry)
        previous = position
        edgeGeometry = geometry
        return changed
    }
}

public extension View {
    func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        ScrollViewReader { proxy in
            self.background(ScrollAttachment(initial: ScrollPositionDelivery(), observesChanges: true) {
                scroll, _, delivery in
                var next = position.wrappedValue
                // A user dragging (or still decelerating an edge request)
                // supersedes the persistent edge; do not fight that motion.
                if scroll.isDragging || delivery.hasUserDeceleration(next, in: scroll) {
                    if !next.isPositionedByUser {
                        next.isPositionedByUser = true
                        position.wrappedValue = next
                    }
                    delivery.userPosition(next)
                    return
                }
                guard delivery.shouldApply(next, to: scroll) else { return }
                next.apply(to: scroll, proxy: proxy, defaultAnchor: anchor)
            })
        }
    }
}
