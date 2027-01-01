import SwiftUI

extension CGRect {
    func isVisible(in viewport: CGRect, threshold: Double) -> Bool {
        let overlap = intersection(viewport)
        guard !isEmpty && !overlap.isEmpty else { return false }
        let fraction = Double((overlap.width * overlap.height) / (width * height))
        return fraction >= threshold
    }
}

public extension View {
    func onScrollVisibilityChange(
        threshold: Double = 0.5,
        _ action: @escaping (Bool) -> Void
    ) -> some View {
        let minimum = min(1, max(0, threshold))
        return background(ScrollAttachment(
            initial: Optional<Bool>.none, observesChanges: true, inContent: true,
            restore: { _, visible in
                if visible == true { DispatchQueue.main.async { action(false) } }
            }
        ) { scroll, marker, previous in
            let frame = marker.convert(marker.bounds, to: scroll)
            let visible = frame.isVisible(in: scroll.bounds, threshold: minimum)
            guard previous != visible else { return }
            previous = visible
            action(visible)
        })
    }
}
