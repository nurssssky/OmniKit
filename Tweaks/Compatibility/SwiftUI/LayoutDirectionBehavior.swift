#if !OMNIKIT_SWIFTUI_PROVIDER
@preconcurrency import SwiftUI
#endif

public enum LayoutDirectionBehavior: Hashable, Sendable {
    case fixed
    case mirrors(in: LayoutDirection)

    public static var mirrors: LayoutDirectionBehavior {
        .mirrors(in: .rightToLeft)
    }
}

public extension Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior {
        .mirrors
    }
}
