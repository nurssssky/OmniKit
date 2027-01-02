import SwiftUI
import UIKit

@frozen
public enum ScrollTransitionPhase: Hashable {
    case topLeading
    case identity
    case bottomTrailing

    public var isIdentity: Bool { self == .identity }
    public var value: Double {
        switch self {
        case .topLeading: return -1
        case .identity: return 0
        case .bottomTrailing: return 1
        }
    }
}

public struct ScrollTransitionConfiguration {
    public struct Threshold {
        // Distance from the viewport boundary to the far edge of the item.
        // Store coefficients so interpolation also works after a resize.
        private let item: Double
        private let viewport: Double
        private let points: Double

        public static let visible = visible(1)
        public static let hidden = visible(0)
        public static var centered: Self { Self(item: 0.5, viewport: 0.5, points: 0) }

        public static func visible(_ amount: Double) -> Self {
            Self(item: min(1, max(0, amount)), viewport: 0, points: 0)
        }

        public func interpolated(towards other: Self, amount: Double) -> Self {
            let t = min(1, max(0, amount))
            // The documented endpoints are the two original thresholds.
            if t == 0 { return self }
            if t == 1 { return other }
            func interpolate(_ a: Double, _ b: Double) -> Double {
                if a.isFinite && b.isFinite {
                    if a.sign != b.sign {
                        // Opposite finite insets can have a nonfinite
                        // difference. Weighted endpoints cannot overflow.
                        return a * (1 - t) + b * t
                    }
                    // Same-sign differences are finite; start at the
                    // nearer endpoint to reduce cancellation near t == 1.
                    return t <= 0.5 ? a + (b - a) * t : b + (a - b) * (1 - t)
                }
                return a + (b - a) * t
            }
            return Self(item: interpolate(item, other.item),
                        viewport: interpolate(viewport, other.viewport),
                        points: interpolate(points, other.points))
        }

        public func inset(by distance: Double) -> Self {
            Self(item: item, viewport: viewport, points: points + distance)
        }

        fileprivate func distance(itemSize: Double, viewportSize: Double) -> Double {
            let sum = viewportSize + itemSize
            // The midpoint of two finite sizes is still finite even when
            // summing their full values overflows. Keep the sum-first path
            // for representable sums, including subnormal dimensions.
            let midpoint = sum.isInfinite && viewportSize.isFinite && itemSize.isFinite
                ? viewportSize / 2 + itemSize / 2 : sum / 2
            return min(midpoint, max(0, itemSize * item + viewportSize * viewport + points))
        }
    }

    private enum Mode {
        case identity
        case animated
        case interactive(UnitCurve)
    }

    private var mode: Mode
    private var thresholdValue = Threshold.visible
    fileprivate var timing: Animation?

    public static let identity = Self(mode: .identity)
    public static let interactive = interactive(timingCurve: .easeInOut)
    public static let animated = animated(.default)

    public static func interactive(timingCurve: UnitCurve = .easeInOut) -> Self {
        Self(mode: .interactive(timingCurve))
    }

    public static func animated(_ animation: Animation = .default) -> Self {
        Self(mode: .animated, timing: animation)
    }

    public func threshold(_ threshold: Threshold) -> Self {
        var copy = self
        copy.thresholdValue = threshold
        return copy
    }

    public func animation(_ animation: Animation) -> Self {
        var copy = self
        copy.timing = animation
        return copy
    }

    fileprivate func amount(distance: Double, item: Double, viewport: Double) -> Double {
        let start = thresholdValue.distance(itemSize: item, viewportSize: viewport)
        guard distance < start || distance <= 0 else { return 0 }
        switch mode {
        case .identity: return 0
        case .animated: return 1
        case .interactive(let curve):
            // The curve progresses from fully hidden to the visible threshold.
            // Return the complementary weight of the edge effect, not the
            // curve evaluated with its input reversed (which swaps ease-in/out).
            return start > 0 ? 1 - curve.value(at: distance / start) : 1
        }
    }
}

private struct ScrollProgress: Equatable {
    var phase = ScrollTransitionPhase.identity
    var amount: Double = 0
}

private struct ScrollTransition<Effect: VisualEffect>: ViewModifier {
    let leading: ScrollTransitionConfiguration
    let trailing: ScrollTransitionConfiguration
    let axis: Axis?
    let transition: @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> Effect
    @State private var progress = ScrollProgress()

    private func interpolatedEffect() -> Effect {
        let identity = transition(EmptyVisualEffect(), .identity)
        guard !progress.phase.isIdentity else { return identity }
        var effect = transition(EmptyVisualEffect(), progress.phase)
        if progress.amount < 1 {
            var difference = effect.animatableData - identity.animatableData
            difference.scale(by: progress.amount)
            effect.animatableData = identity.animatableData + difference
        }
        return effect
    }

    @MainActor
    private func measure(_ scroll: UIScrollView, _ marker: UIView) -> ScrollProgress {
        let frame = marker.convert(marker.bounds, to: scroll)
        let bounds = scroll.bounds
        guard !frame.isEmpty && !bounds.isEmpty else { return ScrollProgress() }
        let horizontal = axis.map { $0 == .horizontal } ??
            (scroll.contentSize.width > bounds.width && scroll.contentSize.height <= bounds.height)
        let reverse = horizontal && scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let first = horizontal ? frame.maxX - bounds.minX : frame.maxY - bounds.minY
        let last = horizontal ? bounds.maxX - frame.minX : bounds.maxY - frame.minY
        let isLeading = (first < last) != reverse
        let configuration = isLeading ? leading : trailing
        let amount = configuration.amount(distance: min(first, last),
                                          item: horizontal ? frame.width : frame.height,
                                          viewport: horizontal ? bounds.width : bounds.height)
        guard amount > 0 else { return ScrollProgress() }
        return ScrollProgress(phase: isLeading ? .topLeading : .bottomTrailing, amount: amount)
    }

    func body(content: Content) -> some View {
        content.modifier(AppliedEffect(effect: interpolatedEffect()))
            .background(ScrollAttachment(initial: (), observesChanges: true, inContent: true) { scroll, marker, _ in
                let next = measure(scroll, marker)
                guard next != progress else { return }
                let phase = next.phase.isIdentity ? progress.phase : next.phase
                let timing = (phase == .topLeading ? leading : trailing).timing
                withAnimation(timing) { progress = next }
            })
    }
}

public extension View {
    func scrollTransition<V: VisualEffect>(
        _ configuration: ScrollTransitionConfiguration = .interactive,
        axis: Axis? = nil,
        transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> V
    ) -> some View {
        scrollTransition(topLeading: configuration, bottomTrailing: configuration, axis: axis, transition: transition)
    }

    func scrollTransition<V: VisualEffect>(
        topLeading: ScrollTransitionConfiguration, bottomTrailing: ScrollTransitionConfiguration,
        axis: Axis? = nil, transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> V
    ) -> some View {
        modifier(ScrollTransition(leading: topLeading, trailing: bottomTrailing, axis: axis, transition: transition))
    }
}
