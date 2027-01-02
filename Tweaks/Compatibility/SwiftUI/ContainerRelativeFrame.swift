import SwiftUI
import UIKit

private struct RelativeFrame: ViewModifier {
    let axes: Axis.Set
    let alignment: Alignment
    let length: (CGFloat, Axis) -> CGFloat
    @Environment(\.containerMargins) private var margins
    @State private var size: CGSize?

    private func dimension(_ axis: Axis) -> CGFloat? {
        guard let size, axes.contains(axis == .horizontal ? .horizontal : .vertical) else { return nil }
        let result = length(axis == .horizontal ? size.width : size.height, axis)
        return result.isFinite ? max(0, result) : nil
    }

    private func measure(_ value: CGSize) {
        let next = CGSize(width: max(0, value.width), height: max(0, value.height))
        if next != size { size = next }
    }

    func body(content: Content) -> some View {
        content.frame(width: dimension(.horizontal), height: dimension(.vertical), alignment: alignment)
            .background(ScrollAttachment(
                initial: (), observesChanges: true, inContent: true,
                outsideScroll: { marker in
                    // Use the nearest controller's safe area for embedded
                    // hosts and split views. Never assume a full-screen window.
                    var responder = marker.next
                    while let current = responder {
                        if let host = current as? UIViewController, let view = host.viewIfLoaded {
                            measure(view.safeAreaLayoutGuide.layoutFrame.size)
                            return
                        }
                        responder = current.next
                    }
                    if let window = marker.window { measure(window.safeAreaLayoutGuide.layoutFrame.size) }
                }
            ) { scroll, _, _ in
                measure(margins.size(in: scroll))
            })
    }
}

public extension View {
    func containerRelativeFrame(
        _ axes: Axis.Set, count: Int, span: Int = 1, spacing: CGFloat, alignment: Alignment = .center
    ) -> some View {
        containerRelativeFrame(axes, alignment: alignment) { size, _ in
            guard count > 0, span > 0 else { return 0 }
            guard size.isFinite, spacing.isFinite else {
                // Preserve dimension()'s existing nonfinite-result policy.
                let cell = (size - spacing * CGFloat(count - 1)) / CGFloat(count)
                return cell * CGFloat(span) + spacing * CGFloat(span - 1)
            }
            if span == count { return size }

            // Algebraically the documented cell formula is
            // size * span/count + spacing * (span-count)/count.
            // Form the ratios before multiplying so an intermediate gap
            // total cannot overflow. Compute the integer difference before
            // converting to CGFloat, even for adjacent very large counts.
            let fraction = CGFloat(span) / CGFloat(count)
            let gapFraction = CGFloat(span - count) / CGFloat(count)

            // Preserve a representable subnormal result when intermediate
            // fractional shares would otherwise round to zero. A power of
            // two leaves normal binary significands unchanged.
            let subnormalScale = CGFloat(sign: .plus,
                exponent: CGFloat.significandBitCount + Int.bitWidth + 2, significand: 1)
            let scale: CGFloat = max(size.magnitude, spacing.magnitude)
                < CGFloat.leastNormalMagnitude * subnormalScale ? subnormalScale : 1
            let length = size * scale
            let gap = spacing * scale
            let result: CGFloat
            if length.sign != gap.sign {
                // Here length + gap cannot overflow. Interpolate from the
                // nearer endpoint, or extrapolate from length, so even
                // large opposing products never have to cancel infinities.
                if span < count && span <= count - span {
                    result = (-gap).addingProduct(length + gap, fraction)
                } else {
                    result = length.addingProduct(length + gap, gapFraction)
                }
            } else {
                result = (length * fraction).addingProduct(gap, gapFraction)
            }
            return result / scale
        }
    }

    func containerRelativeFrame(
        _ axes: Axis.Set, alignment: Alignment = .center
    ) -> some View {
        containerRelativeFrame(axes, alignment: alignment) { size, _ in size }
    }

    func containerRelativeFrame(
        _ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat
    ) -> some View {
        modifier(RelativeFrame(axes: axes, alignment: alignment, length: length))
    }
}
