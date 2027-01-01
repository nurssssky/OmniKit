import SwiftUI

public extension View {
    func animation<V: View>(
        _ animation: Animation?,
        @ViewBuilder body: (PlaceholderContentView<Self>) -> V
    ) -> some View {
        transaction({ transaction in
            if !transaction.disablesAnimations { transaction.animation = animation }
        }, body: body)
    }

    func transaction<V: View>(
        _ transform: @escaping (inout Transaction) -> Void,
        @ViewBuilder body: (PlaceholderContentView<Self>) -> V
    ) -> some View {
        body(PlaceholderContentView(self)).transaction(transform)
    }
}
