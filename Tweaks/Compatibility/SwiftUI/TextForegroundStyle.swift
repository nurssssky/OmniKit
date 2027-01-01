#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension Text {
    func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text {
        if let color = style as? Color {
            return foregroundColor(color)
        }
        return self
    }
}
