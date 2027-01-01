import SwiftUI

public extension View {
    func onScrollTargetVisibilityChange<ID: Hashable>(
        idType: ID.Type, threshold: Double = 0.5, _ action: @escaping ([ID]) -> Void
    ) -> some View {
        let minimum = min(1, max(0, threshold))
        return backgroundPreferenceValue(ScrollTargetPreference.self) { targets in
            GeometryReader { proxy in
                let viewport = CGRect(origin: .zero, size: proxy.size)
                let ids = targets.compactMap { target -> ID? in
                    guard proxy[target.bounds].isVisible(in: viewport, threshold: minimum) else { return nil }
                    return target.id.base as? ID
                }
                Color.clear
                    .allowsHitTesting(false)
                    .modifier(TwoValueOnChange(value: ids, initial: true) { _, visible in action(visible) })
            }
        }
    }
}
