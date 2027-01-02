import SwiftUI

public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior {
    public struct LimitBehavior: Equatable, Sendable {
        private let rawValue: Int

        public static var automatic: Self { Self(rawValue: 0) }
        public static var always: Self { Self(rawValue: 1) }
        public static var never: Self { Self(rawValue: 2) }
        public static var alwaysByOne: Self { Self(rawValue: 3) }
        public static var alwaysByFew: Self { Self(rawValue: 4) }

        fileprivate func limit(in environment: EnvironmentValues, axis: Axis) -> Int? {
            if self == .never { return nil }
            if self == .automatic {
                // Automatic limiting follows the size class of the axis that
                // actually scrolls, independently of the perpendicular axis.
                let sizeClass = axis == .horizontal ? environment.horizontalSizeClass : environment.verticalSizeClass
                guard sizeClass == .compact else { return nil }
            }
            return self == .alwaysByOne ? 1 : 3
        }
    }

    private let limitBehavior: LimitBehavior
    private let anchor: UnitPoint?

    public init(limitBehavior: LimitBehavior = .automatic) {
        self.init(limitBehavior: limitBehavior, anchor: nil)
    }

    public init(limitBehavior: LimitBehavior, anchor: UnitPoint?) {
        self.limitBehavior = limitBehavior
        self.anchor = anchor
    }

    public init(anchor: UnitPoint?) {
        self.init(limitBehavior: .automatic, anchor: anchor)
    }

    public func properties(context: PropertiesContext) -> Properties {
        var result = Properties()
        if limitBehavior == .automatic {
            result.limitsScrolls =
                (context.axes.contains(.horizontal) && limitBehavior.limit(in: context.environment, axis: .horizontal) != nil) ||
                (context.axes.contains(.vertical) && limitBehavior.limit(in: context.environment, axis: .vertical) != nil)
        } else {
            // Explicit limits remain an unconditional policy even if a
            // caller constructs a context with no active scroll axes.
            result.limitsScrolls = limitBehavior != .never
        }
        return result
    }

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard !context.targets.isEmpty else { return }
        let alignment = anchor ?? target.anchor ?? .topLeading
        let rtl = context.layoutDirection == .rightToLeft
        let x = rtl ? 1 - alignment.x : alignment.x
        let y = alignment.y
        let original = context.originalTarget.rect
        let size = context.containerSize
        if context.axes.contains(.horizontal) {
            let limit = limitBehavior.limit(in: context.environment, axis: .horizontal)
            let origins = context.targets.map { $0.minX + ($0.width - size.width) * x }
            target.rect.origin.x = snapped(target.rect.minX, from: original.minX, origins: origins, limit: limit)
        }
        if context.axes.contains(.vertical) {
            let limit = limitBehavior.limit(in: context.environment, axis: .vertical)
            let origins = context.targets.map { $0.minY + ($0.height - size.height) * y }
            target.rect.origin.y = snapped(target.rect.minY, from: original.minY, origins: origins, limit: limit)
        }
    }

    private func snapped(_ proposed: CGFloat, from original: CGFloat, origins: [CGFloat], limit: Int?) -> CGFloat {
        let positions = Set(origins.filter(\.isFinite)).sorted()
        func closest(to point: CGFloat) -> Int? {
            guard !positions.isEmpty, point.isFinite else { return nil }
            // Outside the sorted positions, the end position is nearest
            // regardless of the scale (individual differences could
            // overflow or round to identical values). Within the bounds,
            // binary-search the two adjacent candidates before comparing.
            var low = 0
            var high = positions.count
            while low < high {
                let mid = low + (high - low) / 2
                if positions[mid] < point { low = mid + 1 }
                else { high = mid }
            }
            if low == 0 { return 0 }
            if low == positions.count { return low - 1 }
            let left = positions[low - 1]
            let right = positions[low]
            let leftDistance = point - left
            let rightDistance = right - point
            if leftDistance < rightDistance { return low - 1 }
            if rightDistance < leftDistance { return low }

            // Preserve a lower-position midpoint tie while avoiding a
            // false tie from rounded equal distances at large scales.
            let midpoint = left < 0 && right > 0
                ? (left + right) / 2
                : left + (right - left) / 2
            return point > midpoint ? low : low - 1
        }
        guard let index = closest(to: proposed) else { return proposed }
        guard let limit, let start = closest(to: original) else { return positions[index] }
        return positions[max(start - limit, min(start + limit, index))]
    }
}

public extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior {
    // Keep these declarative conveniences client-emitted, like the public
    // SwiftUI factories, and reuse the existing behavior initializers.
    @_alwaysEmitIntoClient
    static var viewAligned: ViewAlignedScrollTargetBehavior { .init() }

    @_alwaysEmitIntoClient
    static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior) -> Self {
        .init(limitBehavior: limitBehavior)
    }

    @_alwaysEmitIntoClient
    static func viewAligned(anchor: UnitPoint?) -> Self {
        .init(anchor: anchor)
    }

    @_alwaysEmitIntoClient
    static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior, anchor: UnitPoint?) -> Self {
        .init(limitBehavior: limitBehavior, anchor: anchor)
    }
}
