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

    public init<ID: Hashable & Sendable>(idType: ID.Type) {
        self.idType = ObjectIdentifier(idType)
    }

    public init<ID: Hashable & Sendable>(id: ID, anchor: UnitPoint? = nil) {
        self.init(idType: ID.self)
        scrollTo(id: id, anchor: anchor)
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type, edge: Edge) {
        self.init(idType: idType)
        self.edge = edge
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type, point: CGPoint) {
        self.init(idType: idType, x: point.x, y: point.y)
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type, x: CGFloat, y: CGFloat) {
        self.init(idType: idType)
        self.x = x
        self.y = y
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type, x: CGFloat) {
        self.init(idType: idType)
        self.x = x
    }

    public init<ID: Hashable & Sendable>(idType: ID.Type, y: CGFloat) {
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
        lhs.viewID.map { AnyHashable($0) } == rhs.viewID.map { AnyHashable($0) }
    }

    @MainActor
    fileprivate func apply(to scroll: UIScrollView, proxy: ScrollViewProxy, defaultAnchor: UnitPoint?) {
        guard !isPositionedByUser else { return }
        if let viewID {
            proxy.scrollTo(viewID, anchor: anchor ?? defaultAnchor)
            return
        }
        let limits = scroll.omniOffsetLimits
        let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        var offset = scroll.contentOffset
        switch edge {
        case .top: offset.y = limits.minY
        case .bottom: offset.y = limits.maxY
        case .leading: offset.x = rtl ? limits.maxX : limits.minX
        case .trailing: offset.x = rtl ? limits.minX : limits.maxX
        case nil:
            if let x { offset.x = min(limits.maxX, max(limits.minX, x)) }
            if let y { offset.y = min(limits.maxY, max(limits.minY, y)) }
        }
        if offset != scroll.contentOffset { scroll.setContentOffset(offset, animated: false) }
    }
}

public extension View {
    func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        ScrollViewReader { proxy in
            self.background(ScrollAttachment(initial: Optional<ScrollPosition>.none, observesChanges: true) {
                scroll, _, previous in
                var next = position.wrappedValue
                if scroll.isDragging {
                    if !next.isPositionedByUser {
                        next.isPositionedByUser = true
                        position.wrappedValue = next
                    }
                    previous = next
                    return
                }
                guard previous != next, scroll.contentSize != .zero else { return }
                previous = next
                next.apply(to: scroll, proxy: proxy, defaultAnchor: anchor)
            })
        }
    }
}
