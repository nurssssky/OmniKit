import SwiftUI
import UIKit

private struct PresentationLayout<Sizing: PresentationSizing>: Layout {
    let sizing: Sizing

    struct Cache {
        var placed: CGSize?
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    // Keep the last placed size across content changes. Layout's default
    // updateCache discards it whenever the subviews change.
    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        if subviews.isEmpty { cache.placed = nil }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let measurement = PresentationMeasurement(child)
        defer { measurement.subview = nil }
        let context = PresentationSizingContext(available: proposal, previous: cache.placed)
        let requested = sizing.proposedSize(for: PresentationSizingRoot(measurement: measurement), context: context)
        // Constrain fixed dimensions before measuring the content. The
        // final size is bounded by the host; measuring at an oversized width
        // first would, for example, underestimate the ideal wrapped height
        // when the content is subsequently placed at the narrower width.
        func bounded(_ value: CGFloat?, _ limit: CGFloat?) -> CGFloat? {
            guard let value, value.isFinite, let limit, limit.isFinite else { return value }
            return max(0, min(value, limit))
        }
        let initial = ProposedViewSize(width: bounded(requested.width, proposal.width),
                                       height: bounded(requested.height, proposal.height))
        var intrinsic = child.sizeThatFits(initial)
        // When both axes are ideal, clipping the result of the first probe
        // would place content at dimensions it was never measured at. Offer
        // only the overflowing axes, so the child can wrap or preserve its
        // aspect ratio without expanding into otherwise unused space.
        if initial.width == nil && initial.height == nil {
            func constraint(_ ideal: CGFloat, _ limit: CGFloat?) -> CGFloat? {
                guard let limit, limit.isFinite, ideal.isFinite, ideal > limit else { return nil }
                return max(0, limit)
            }
            let width = constraint(intrinsic.width, proposal.width)
            let height = constraint(intrinsic.height, proposal.height)
            if width != nil || height != nil {
                intrinsic = child.sizeThatFits(ProposedViewSize(width: width, height: height))
            }
        }
        func dimension(_ value: CGFloat?, _ fallback: CGFloat, _ limit: CGFloat?) -> CGFloat {
            let desired = value.flatMap { $0.isFinite ? $0 : nil } ?? fallback
            return max(0, min(desired, limit ?? .infinity))
        }
        return CGSize(width: dimension(requested.width, intrinsic.width, proposal.width),
                      height: dimension(requested.height, intrinsic.height, proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        cache.placed = bounds.size
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                              proposal: ProposedViewSize(bounds.size))
    }
}

// Advertise the measured size to UIKit only for a presented controller.
// Preserve an application change to preferredContentSize during teardown.
private struct PreferredPresentationSize: UIViewRepresentable {
    func makeUIView(context: Context) -> Marker { Marker() }
    func updateUIView(_ view: Marker, context: Context) { view.setNeedsLayout() }
    static func dismantleUIView(_ view: Marker, coordinator: ()) { view.restore() }

    final class Marker: UIView {
        private weak var host: UIViewController?
        private var ownership = PreferredPresentationSizeOwnership()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
            if window == nil { restore() } else { setNeedsLayout() }
        }

        func restore() {
            let controller = host
            let restoration = ownership.restoration(current: controller?.preferredContentSize)
            host = nil
            if let controller, let restoration {
                controller.preferredContentSize = restoration
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard window != nil && !bounds.isEmpty else { return }
            var responder = next
            while let current = responder {
                if let controller = current as? UIViewController {
                    let style = controller.modalPresentationStyle
                    guard controller.presentingViewController != nil || style == .formSheet ||
                            style == .pageSheet || style == .popover else { return }
                    if controller !== host {
                        restore()
                        host = controller
                    }
                    if let assignment = ownership.assignment(current: controller.preferredContentSize,
                                                             desired: bounds.size) {
                        controller.preferredContentSize = assignment
                    }
                    return
                }
                responder = current.next
            }
        }
    }
}

public extension View {
    func presentationSizing<Sizing: PresentationSizing>(_ sizing: Sizing) -> some View {
        PresentationLayout(sizing: sizing) { _UnaryViewAdaptor(self) }
            .background(PreferredPresentationSize())
    }
}
