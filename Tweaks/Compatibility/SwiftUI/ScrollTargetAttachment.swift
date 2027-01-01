import SwiftUI
import UIKit

private struct TargetState {
    var previousPaging: Bool?
    var previousViewport: CGSize?
    var previousContainer: CGSize?
    var previousContent: CGSize?
    var dragOrigin: CGRect?
    var releaseVelocity: CGVector?

    @MainActor
    mutating func recordPan(_ scroll: UIScrollView) {
        let pan = scroll.panGestureRecognizer
        switch pan.state {
        case .began:
            dragOrigin = scroll.bounds
            releaseVelocity = nil
        case .ended:
            let velocity = pan.velocity(in: scroll)
            releaseVelocity = CGVector(dx: -velocity.x, dy: -velocity.y)
        case .failed, .cancelled:
            dragOrigin = nil
            releaseVelocity = nil
        default:
            break
        }
    }

    @MainActor
    mutating func apply<B: ScrollTargetBehavior>(_ behavior: B, to scroll: UIScrollView,
                                                frames: [CGRect], environment: EnvironmentValues) {
        if behavior is PagingScrollTargetBehavior {
            if previousPaging == nil { previousPaging = scroll.isPagingEnabled }
            if !scroll.isPagingEnabled { scroll.isPagingEnabled = true }
            return
        }
        guard scroll.contentSize != .zero else { return }
        let viewport = scroll.bounds
        // TargetContext.containerSize excludes the scroll view's applied
        // insets. adjustedContentInset already incorporates safe-area policy.
        let insets = scroll.adjustedContentInset
        let container = CGSize(width: max(0, viewport.width - insets.left - insets.right),
                               height: max(0, viewport.height - insets.top - insets.bottom))
        let resized = previousViewport != viewport.size || previousContainer != container
            || previousContent != scroll.contentSize
        guard resized || releaseVelocity != nil else { return }
        let velocity = releaseVelocity ?? .zero
        let animated = releaseVelocity != nil
        let original = dragOrigin ?? viewport
        previousViewport = viewport.size
        previousContainer = container
        previousContent = scroll.contentSize
        if animated {
            releaseVelocity = nil
            dragOrigin = nil
        }
        let limits = scroll.omniOffsetLimits
        var axes: Axis.Set = []
        if limits.width > 0 || scroll.alwaysBounceHorizontal { axes.insert(.horizontal) }
        if limits.height > 0 || scroll.alwaysBounceVertical { axes.insert(.vertical) }
        guard !axes.isEmpty else { return }
        let context = ScrollTargetBehaviorContext(
            originalTarget: ScrollTarget(rect: original), velocity: velocity,
            contentSize: scroll.contentSize, containerSize: container, axes: axes,
            environment: environment, targets: frames.map { $0.offsetBy(dx: viewport.minX, dy: viewport.minY) }
        )
        // Approximate UIKit's projected resting position without taking the
        // scroll delegate away from SwiftUI. Velocity is in points per second.
        let rate = scroll.decelerationRate.rawValue
        let factor = rate > 0 && rate < 1 ? rate / (1000 * (1 - rate)) : 0
        var target = ScrollTarget(rect: viewport.offsetBy(dx: velocity.dx * factor, dy: velocity.dy * factor))
        behavior.updateTarget(&target, context: context)
        var offset = viewport.origin
        let anchor = target.anchor ?? .topLeading
        let x = environment.layoutDirection == .rightToLeft ? 1 - anchor.x : anchor.x
        if axes.contains(.horizontal) {
            let proposed = target.rect.minX + (target.rect.width - viewport.width) * x
            if proposed.isFinite { offset.x = min(limits.maxX, max(limits.minX, proposed)) }
        }
        if axes.contains(.vertical) {
            let proposed = target.rect.minY + (target.rect.height - viewport.height) * anchor.y
            if proposed.isFinite { offset.y = min(limits.maxY, max(limits.minY, proposed)) }
        }
        if offset != viewport.origin && (!scroll.isDragging || animated) {
            scroll.setContentOffset(offset, animated: animated)
        }
    }
}

private struct TargetBehaviorModifier<B: ScrollTargetBehavior>: ViewModifier {
    let behavior: B
    @Environment(\.self) private var environment

    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(ScrollTargetPreference.self) { targets in
            GeometryReader { proxy in
                let frames = targets.map { proxy[$0.bounds] }
                ScrollAttachment(
                    initial: TargetState(), observesChanges: true,
                    restore: { scroll, state in
                        if let previous = state.previousPaging, scroll.isPagingEnabled {
                            scroll.isPagingEnabled = previous
                        }
                    },
                    pan: { scroll, state in state.recordPan(scroll) }
                ) { scroll, _, state in
                    state.apply(behavior, to: scroll, frames: frames, environment: environment)
                }
            }
        }
    }
}

public extension View {
    func scrollTargetBehavior<T: ScrollTargetBehavior>(_ behavior: T) -> some View {
        modifier(TargetBehaviorModifier(behavior: behavior))
    }
}
