import SwiftUI
import UIKit

@frozen
public enum ScrollPhase: Hashable, Sendable {
    case idle
    case tracking
    case interacting
    case decelerating
    case animating

    public var isScrolling: Bool { self != .idle }
}

public struct ScrollPhaseChangeContext {
    public let geometry: ScrollGeometry
    public let velocity: CGVector?
}

@MainActor
private final class PhaseHistory {
    var phase = ScrollPhase.idle
    var offset: CGPoint?
    private let idleConfirmation = ScrollPhaseIdleConfirmation()

    func observe(_ scroll: UIScrollView, confirmIdle: Bool = false,
                 action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) {
        // Refresh the callback even if the current offset did not move while
        // the confirmation timer is pending. A SwiftUI update can replace it.
        let confirmation: @MainActor () -> Void = { [weak self, weak scroll] in
            guard let self, let scroll else { return }
            self.observe(scroll, confirmIdle: true, action: action)
        }
        idleConfirmation.replace(confirmation)
        let moved = offset.map { $0 != scroll.contentOffset } ?? false
        offset = scroll.contentOffset
        let next: ScrollPhase
        if scroll.isDragging {
            next = .interacting
        } else if scroll.isDecelerating {
            next = .decelerating
        } else if scroll.isTracking {
            next = .tracking
        } else if moved {
            next = .animating
        } else if !confirmIdle && idleConfirmation.isPending {
            // SwiftUI can refresh the marker while a scroll is still moving.
            return
        } else {
            next = .idle
        }
        let old = phase
        phase = next
        if old != next {
            let velocity = scroll.panGestureRecognizer.velocity(in: scroll)
            action(old, next, ScrollPhaseChangeContext(
                geometry: ScrollGeometry(scroll),
                velocity: scroll.isDragging ? CGVector(dx: -velocity.x, dy: -velocity.y) : nil
            ))
        }

        // iOS 16 has no delegate-free end-of-deceleration notification.
        // Confirm that movement has stopped before delivering idle.
        if next == .animating || next == .decelerating {
            idleConfirmation.schedule(confirmation)
        } else {
            idleConfirmation.cancel()
        }
    }
}

public extension View {
    func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase) -> Void) -> some View {
        onScrollPhaseChange { old, new, _ in action(old, new) }
    }

    func onScrollPhaseChange(
        _ action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void
    ) -> some View {
        background(ScrollAttachment(initial: Optional<PhaseHistory>.none, observesChanges: true) { scroll, _, history in
            if history == nil { history = PhaseHistory() }
            history?.observe(scroll, action: action)
        })
    }
}
