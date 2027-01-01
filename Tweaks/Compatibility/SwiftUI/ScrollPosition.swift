#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

private struct ScrollPositionModifier<ID: Hashable>: ViewModifier {
    @Binding var id: ID?
    let anchor: UnitPoint?

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.onChange(of: id) { target in
                guard let target else { return }
                proxy.scrollTo(target, anchor: anchor)
            }
        }
    }
}

public extension View {
    func scrollPosition<T: Hashable>(
        id: Binding<T?>,
        anchor: UnitPoint? = nil
    ) -> some View {
        modifier(ScrollPositionModifier(id: id, anchor: anchor))
    }
}
