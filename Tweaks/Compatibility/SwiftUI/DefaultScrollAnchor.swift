import SwiftUI
import UIKit

public struct ScrollAnchorRole: Hashable, Sendable {
    private let value: UInt8
    public static let initialOffset = ScrollAnchorRole(value: 0)
    public static let sizeChanges = ScrollAnchorRole(value: 1)
    public static let alignment = ScrollAnchorRole(value: 2)
}

private struct AnchorState {
    var limits: CGRect?
    var addedInsets = UIEdgeInsets.zero

    @MainActor
    mutating func update(_ scroll: UIScrollView, anchor: UnitPoint?, role: ScrollAnchorRole?) {
        var baseInsets = scroll.contentInset
        baseInsets.top -= addedInsets.top
        baseInsets.left -= addedInsets.left
        guard let anchor else {
            if baseInsets != scroll.contentInset { scroll.contentInset = baseInsets }
            self = AnchorState()
            return
        }
        let x = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft ? 1 - anchor.x : anchor.x
        let y = anchor.y
        if role == nil || role == .alignment {
            let adjusted = scroll.adjustedContentInset
            let spaceX = scroll.bounds.width - scroll.contentSize.width - adjusted.left - adjusted.right + addedInsets.left
            let spaceY = scroll.bounds.height - scroll.contentSize.height - adjusted.top - adjusted.bottom + addedInsets.top
            addedInsets.left = max(0, spaceX) * x
            addedInsets.top = max(0, spaceY) * y
            baseInsets.left += addedInsets.left
            baseInsets.top += addedInsets.top
        } else {
            // A modifier update can change its role without replacing the
            // attachment's state. Release only this attachment's alignment
            // contribution when the new role no longer owns it.
            addedInsets = .zero
        }
        if scroll.contentInset != baseInsets { scroll.contentInset = baseInsets }

        let next = scroll.omniOffsetLimits
        defer { limits = next }
        var offset = scroll.contentOffset
        if let old = limits {
            guard role == nil || role == .sizeChanges else { return }
            guard !scroll.isDragging && !scroll.isDecelerating && next != old else { return }
            offset.x += (next.minX - old.minX) + (next.width - old.width) * x
            offset.y += (next.minY - old.minY) + (next.height - old.height) * y
            offset.x = min(next.maxX, max(next.minX, offset.x))
            offset.y = min(next.maxY, max(next.minY, offset.y))
        } else if role == nil || role == .initialOffset {
            offset.x = next.minX + next.width * x
            offset.y = next.minY + next.height * y
        }
        if scroll.contentOffset != offset { scroll.setContentOffset(offset, animated: false) }
    }
}

public extension View {
    func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
        anchoredScrollView(anchor, role: nil)
    }

    func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View {
        anchoredScrollView(anchor, role: role)
    }

    private func anchoredScrollView(_ anchor: UnitPoint?, role: ScrollAnchorRole?) -> some View {
        background(ScrollAttachment(initial: AnchorState(), observesChanges: true, restore: { scroll, state in
            if state.addedInsets != .zero {
                var insets = scroll.contentInset
                insets.top -= state.addedInsets.top
                insets.left -= state.addedInsets.left
                scroll.contentInset = insets
            }
        }) { scroll, _, state in
            guard scroll.contentSize != .zero else { return }
            state.update(scroll, anchor: anchor, role: role)
        })
    }
}
