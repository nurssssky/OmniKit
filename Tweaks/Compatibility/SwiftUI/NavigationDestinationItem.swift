#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension View {
    func navigationDestination<D: Hashable, C: View>(
        item: Binding<D?>,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View {
        let isPresented = Binding<Bool>(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } }
        )
        return navigationDestination(isPresented: isPresented) {
            if let value = item.wrappedValue {
                destination(value)
            }
        }
    }
}
