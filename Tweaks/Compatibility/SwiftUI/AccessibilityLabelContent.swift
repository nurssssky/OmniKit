import SwiftUI

public extension View {
    @ViewBuilder
    func accessibilityLabel<V: View>(@ViewBuilder content: (PlaceholderContentView<Self>) -> V) -> some View {
        let label = content(PlaceholderContentView(self))
        if let text = label as? Text {
            accessibilityLabel(text)
        } else {
            // SwiftUI 16 cannot isolate the label's view graph. It can expose
            // the supplied view as the accessibility representation.
            accessibilityRepresentation { label }
        }
    }
}
