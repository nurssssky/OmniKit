#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct SafeAreaPaddingModifier: ViewModifier {
    public var edges: Edge.Set
    public var insets: EdgeInsets?

    public init(edges: Edge.Set = .all, insets: EdgeInsets? = nil) {
        self.edges = edges
        self.insets = insets
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        if let insets {
            content.padding(insets)
        } else {
            content.padding(edges)
        }
    }
}
