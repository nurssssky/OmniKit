import SwiftUI

public struct PagingScrollTargetBehavior: ScrollTargetBehavior {
    public init() {}

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let size = context.containerSize
        if context.axes.contains(.horizontal), size.width > 0 {
            target.rect.origin.x = (target.rect.minX / size.width).rounded() * size.width
        }
        if context.axes.contains(.vertical), size.height > 0 {
            target.rect.origin.y = (target.rect.minY / size.height).rounded() * size.height
        }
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
