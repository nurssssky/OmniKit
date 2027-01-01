#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

struct ToolbarVisibilityModifier: ViewModifier {
    let visibility: Visibility
    let bars: [ToolbarPlacement]
    let backgroundOnly: Bool

    func body(content: Content) -> some View {
        let effectiveBars = bars.isEmpty ? [ToolbarPlacement.automatic] : bars
        var view = AnyView(content)
        for bar in effectiveBars {
            view = backgroundOnly
                ? AnyView(view.toolbarBackground(visibility, for: bar))
                : AnyView(view.toolbar(visibility, for: bar))
        }
        return view
    }
}

public extension View {
    func toolbarBackgroundVisibility(
        _ visibility: Visibility,
        for bars: ToolbarPlacement...
    ) -> some View {
        modifier(ToolbarVisibilityModifier(
            visibility: visibility,
            bars: bars,
            backgroundOnly: true
        ))
    }
}
