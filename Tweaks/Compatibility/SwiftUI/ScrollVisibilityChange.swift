import SwiftUI

extension CGRect {
    func isVisible(in viewport: CGRect, threshold: Double) -> Bool {
        func hasFinitePositiveSize(_ rect: CGRect) -> Bool {
            !rect.isNull && !rect.isInfinite
                && rect.origin.x.isFinite && rect.origin.y.isFinite
                && rect.size.width.isFinite && rect.size.height.isFinite
                && rect.size.width > 0 && rect.size.height > 0
        }

        if hasFinitePositiveSize(self), hasFinitePositiveSize(viewport) {
            func share(origin: CGFloat, length: CGFloat,
                       otherOrigin: CGFloat, otherLength: CGFloat) -> Double? {
                // Subtract origins first. Computing each absolute end
                // can round away a real overlap or overflow, even though
                // the rectangle origins and extents are all finite.
                let displacement = otherOrigin - origin
                let overlap = displacement >= 0
                    ? min(length - displacement, otherLength)
                    : min(length, otherLength + displacement)
                guard overlap > 0 else { return nil }
                // The positive extent (not the rounded ratio) decides
                // whether rectangles merely touch or actually overlap.
                return Double(overlap / length)
            }
            guard let horizontal = share(origin: origin.x, length: size.width,
                                         otherOrigin: viewport.origin.x, otherLength: viewport.size.width),
                  let vertical = share(origin: origin.y, length: size.height,
                                       otherOrigin: viewport.origin.y, otherLength: viewport.size.height) else {
                return false
            }
            return horizontal * vertical >= threshold
        }

        // Preserve CGRect's established handling of special and signed
        // rectangles outside the ordinary finite positive-size path.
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
