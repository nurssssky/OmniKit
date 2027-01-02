import SwiftUI

extension CGRect {
    func isVisible(in viewport: CGRect, threshold: Double) -> Bool {
        let overlap = intersection(viewport)
        guard !isEmpty && !overlap.isEmpty else { return false }
        // Form dimensionless coverage ratios before multiplying. The
        // raw area products can overflow or underflow at finite sizes.
        let fraction = Double(overlap.width / width) * Double(overlap.height / height)
        return fraction >= threshold
    }
}

private struct ScrollVisibilityModifier: ViewModifier {
    let minimum: Double
    let action: (Bool) -> Void
    @State private var delivery = ScrollVisibilityDelivery()

    func body(content: Content) -> some View {
        content.background(ScrollAttachment(
            initial: (), observesChanges: true, inContent: true,
            restore: { _, _ in delivery.detach(action: action) }
        ) { scroll, marker, _ in
            let frame = marker.convert(marker.bounds, to: scroll)
            delivery.observe(frame.isVisible(in: scroll.bounds, threshold: minimum), action: action)
        })
    }
}

public extension View {
    func onScrollVisibilityChange(
        threshold: Double = 0.5,
        _ action: @escaping (Bool) -> Void
    ) -> some View {
        modifier(ScrollVisibilityModifier(minimum: min(1, max(0, threshold)), action: action))
    }
}
