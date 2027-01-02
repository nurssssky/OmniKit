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
        let rounded = (origin / size).rounded() * size
        if rounded.isFinite { return rounded }

        // Even when the page quotient overflows, the remainder is finite.
        // Recover the adjacent page origins without forming that quotient.
        let remainder = origin.truncatingRemainder(dividingBy: size)
        let towardZero = origin - remainder
        let distance = abs(remainder)
        if distance < size - distance { return towardZero }

        // Retain the existing away-from-zero tie rule. If the nearest
        // page itself is outside CGFloat's finite range, the other
        // neighboring page is the closest finite candidate.
        let awayFromZero = towardZero + (origin < 0 ? -size : size)
        return awayFromZero.isFinite ? awayFromZero : towardZero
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
