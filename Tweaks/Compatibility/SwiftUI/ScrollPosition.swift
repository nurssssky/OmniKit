#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

private struct ScrollPositionModifier<ID: Hashable>: ViewModifier {
    @Binding var id: ID?
    let anchor: UnitPoint?
    @State private var initialDelivery = ScrollInitialDelivery()

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .onAppear {
                    // Read the live Binding when the native scroll targets
                    // have been laid out, not an earlier captured ID.
                    let binding = _id
                    let initialAnchor = anchor
                    initialDelivery.appear {
                        guard let target = binding.wrappedValue else { return }
                        proxy.scrollTo(target, anchor: initialAnchor)
                    }
                }
                .onChange(of: id) { target in
                    initialDelivery.bindingChanged()
                    guard let target else { return }
                    proxy.scrollTo(target, anchor: anchor)
                }
                .onDisappear {
                    initialDelivery.disappear()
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
