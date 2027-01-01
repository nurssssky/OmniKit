#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension ContentTransition {
    static func numericText(value: Double) -> ContentTransition {
        .numericText(countsDown: false)
    }
}
