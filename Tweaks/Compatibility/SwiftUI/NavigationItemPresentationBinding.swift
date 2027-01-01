#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

// A native pop supplies its transaction to the Boolean binding. Forward it
// to the actual item binding, and don't publish nil for an already empty item.
// A true write cannot manufacture an arbitrary item; replacement/reads are
// still driven by the caller's item binding.
func navigationItemPresentationBinding<D: Hashable>(_ item: Binding<D?>) -> Binding<Bool> {
    Binding(
        get: { item.wrappedValue != nil },
        set: { isPresented, transaction in
            guard !isPresented, item.wrappedValue != nil else { return }
            item.transaction(transaction).wrappedValue = nil
        }
    )
}
