#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension View {
    func navigationDestination<D: Hashable, C: View>(
        item: Binding<D?>,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View {
        let isPresented = navigationItemPresentationBinding(item)
        return navigationDestination(isPresented: isPresented) {
            if let value = item.wrappedValue {
                destination(value)
            }
        }
    }
}
