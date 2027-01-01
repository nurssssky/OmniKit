#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct ContainerBackgroundPlacement: Sendable, Hashable {
    fileprivate let rawValue: Int

    private init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let navigation = ContainerBackgroundPlacement(rawValue: 0)
    public static let navigationSplitView = ContainerBackgroundPlacement(rawValue: 1)
}

private struct ContainerBackgroundModifier<Style: ShapeStyle>: ViewModifier {
    let style: Style
    let container: ContainerBackgroundPlacement

    @ViewBuilder
    func body(content: Content) -> some View {
        if container == .navigation {
            content.toolbarBackground(style, for: .navigationBar)
        } else {
            content
        }
    }
}

public extension View {
    func containerBackground<S: ShapeStyle>(
        _ style: S,
        for container: ContainerBackgroundPlacement
    ) -> some View {
        modifier(ContainerBackgroundModifier(style: style, container: container))
    }
}
