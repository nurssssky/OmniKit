import SwiftUI

public struct PagingScrollTargetBehavior: ScrollTargetBehavior {
    public init() {}

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let size = context.containerSize
        if context.axes.contains(.horizontal), size.width.isFinite, size.width > 0 {
            target.rect.origin.x = pageOrigin(target.rect.minX, size: size.width)
        }
        if context.axes.contains(.vertical), size.height.isFinite, size.height > 0 {
            target.rect.origin.y = pageOrigin(target.rect.minY, size: size.height)
        }
    }

    private func pageOrigin(_ origin: CGFloat, size: CGFloat) -> CGFloat {
        guard origin.isFinite else { return origin }
        // Compare distances to the two grid neighbors directly. A rounded
        // quotient can land on a false half-page tie even at ordinary sizes,
        // or overflow altogether when the pages are very small.
        let magnitude = abs(origin)
        let distance = magnitude.truncatingRemainder(dividingBy: size)
        let otherDistance = size - distance
        var snapped = magnitude - distance
        if distance >= otherDistance {
            // At or beyond halfway, the remaining distance is exact (the
            // operands differ by at most a factor of two). Add it to the
            // original magnitude, retaining the lower page if it overflows.
            let next = magnitude + otherDistance
            if next.isFinite { snapped = next }
        }
        return origin.sign == .minus ? -snapped : snapped
    }

    public func properties(context: PropertiesContext) -> Properties {
        var result = Properties()
        result.limitsScrolls = true
        return result
    }
}

public extension ScrollTargetBehavior where Self == PagingScrollTargetBehavior {
    // Match the source-level factory (client-emitted in SwiftUI's public
    // API) without requiring an extra packaged runtime export.
    @_alwaysEmitIntoClient
    static var paging: PagingScrollTargetBehavior { .init() }
}
