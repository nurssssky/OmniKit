import SwiftUI
import UIKit

public struct ContentMarginPlacement: Hashable, Sendable {
    private let rawValue: Int
    public static var automatic: Self { Self(rawValue: 0) }
    public static var scrollContent: Self { Self(rawValue: 1) }
    public static var scrollIndicators: Self { Self(rawValue: 2) }
}

// Own only the edges this modifier has changed. Leave unrelated UIKit
// adjustments intact when margins are removed or a view is detached.
private struct MarginEdits {
    typealias Side = WritableKeyPath<UIEdgeInsets, CGFloat>
    var changes: [Side: (original: CGFloat, written: CGFloat)] = [:]

    mutating func applying(_ desired: [Side: CGFloat], to current: UIEdgeInsets) -> UIEdgeInsets {
        var next = current
        for (side, change) in changes where next[keyPath: side] == change.written {
            next[keyPath: side] = change.original
        }
        changes.removeAll(keepingCapacity: true)
        for (side, value) in desired where value.isFinite {
            changes[side] = (next[keyPath: side], value)
            next[keyPath: side] = value
        }
        return next
    }
}

private struct MarginState {
    var content = MarginEdits()
    var horizontal = MarginEdits()
    var vertical = MarginEdits()

    @MainActor
    mutating func apply(to scroll: UIScrollView, contentEdges: Edge.Set = [], indicatorEdges: Edge.Set = [],
                        insets: EdgeInsets? = nil) {
        func changes(_ edges: Edge.Set) -> [MarginEdits.Side: CGFloat] {
            var desired: [MarginEdits.Side: CGFloat] = [:]
            guard let insets else { return desired }
            let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
            if edges.contains(.top) { desired[\.top] = insets.top }
            if edges.contains(.bottom) { desired[\.bottom] = insets.bottom }
            if edges.contains(.leading) { desired[rtl ? \.right : \.left] = insets.leading }
            if edges.contains(.trailing) { desired[rtl ? \.left : \.right] = insets.trailing }
            return desired
        }
        let margins = changes(contentEdges)
        let indicators = changes(indicatorEdges)
        let next = content.applying(margins, to: scroll.contentInset)
        if next != scroll.contentInset {
            let old = scroll.omniOffsetLimits
            var offset = scroll.contentOffset
            scroll.contentInset = next
            if !scroll.isTracking && !scroll.isDecelerating {
                let limits = scroll.omniOffsetLimits
                if offset.x == old.minX { offset.x = limits.minX }
                if offset.y == old.minY { offset.y = limits.minY }
                if offset != scroll.contentOffset { scroll.setContentOffset(offset, animated: false) }
            }
        }
        let h = horizontal.applying(indicators, to: scroll.horizontalScrollIndicatorInsets)
        let v = vertical.applying(indicators, to: scroll.verticalScrollIndicatorInsets)
        if h != scroll.horizontalScrollIndicatorInsets { scroll.horizontalScrollIndicatorInsets = h }
        if v != scroll.verticalScrollIndicatorInsets { scroll.verticalScrollIndicatorInsets = v }
    }
}

// The hosted scroll view resets contentInset during SwiftUI layout. Read
// declared margins while measuring descendants, so these transient resets
// cannot create a measure -> resize -> reset feedback loop.
struct ContainerMargins: Equatable {
    var top: CGFloat?
    var leading: CGFloat?
    var bottom: CGFloat?
    var trailing: CGFloat?
    var viewport: CGSize?
    var contentEdges: Edge.Set = []
    var indicatorEdges: Edge.Set = []

    @MainActor
    func size(in scroll: UIScrollView) -> CGSize {
        let bounds = viewport ?? scroll.bounds.size
        let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let actual = scroll.adjustedContentInset
        let manual = scroll.contentInset
        // The declared margins replace the manually applied inset, not the
        // additional safe-area adjustment UIKit includes in adjustedContentInset.
        // Separating those components also survives transient manual inset resets.
        func effective(_ declared: CGFloat?, _ adjusted: CGFloat, _ current: CGFloat) -> CGFloat {
            // MarginEdits never installs a nonfinite declaration. Use
            // the actual adjusted inset for that edge in measurements too.
            guard let declared, declared.isFinite else { return adjusted }
            return declared + (adjusted - current)
        }
        let left = effective(rtl ? trailing : leading, actual.left, manual.left)
        let right = effective(rtl ? leading : trailing, actual.right, manual.right)
        let upper = effective(top, actual.top, manual.top)
        let lower = effective(bottom, actual.bottom, manual.bottom)
        return CGSize(width: bounds.width - left - right,
                      height: bounds.height - upper - lower)
    }
}

private struct MarginKey: EnvironmentKey {
    static let defaultValue = ContainerMargins()
}

extension EnvironmentValues {
    var containerMargins: ContainerMargins {
        get { self[MarginKey.self] }
        set { self[MarginKey.self] = newValue }
    }
}

private struct ScrollMargins: ViewModifier {
    let edges: Edge.Set
    let insets: EdgeInsets?
    let placement: ContentMarginPlacement
    @Environment(\.containerMargins) private var inherited
    @State private var viewport: CGSize?

    func body(content: Content) -> some View {
        // A nil or nonfinite declaration is never installed by MarginEdits.
        // Leave those edges (and their viewport) available to nested modifiers.
        var finite: Edge.Set = []
        if let insets {
            if insets.top.isFinite { finite.insert(.top) }
            if insets.leading.isFinite { finite.insert(.leading) }
            if insets.bottom.isFinite { finite.insert(.bottom) }
            if insets.trailing.isFinite { finite.insert(.trailing) }
        }
        let applicable = edges.intersection(finite)
        let contentEdges = placement == .scrollIndicators ? [] : applicable.subtracting(inherited.contentEdges)
        let indicatorEdges = placement == .scrollContent ? [] : applicable.subtracting(inherited.indicatorEdges)
        var margins = inherited
        if let insets {
            if contentEdges.contains(.leading) { margins.leading = insets.leading }
            if contentEdges.contains(.trailing) { margins.trailing = insets.trailing }
            if contentEdges.contains(.top) { margins.top = insets.top }
            if contentEdges.contains(.bottom) { margins.bottom = insets.bottom }
            margins.contentEdges.formUnion(contentEdges)
            margins.indicatorEdges.formUnion(indicatorEdges)
        }
        if !contentEdges.isEmpty { margins.viewport = viewport }
        return content.environment(\.containerMargins, margins)
            .background(ScrollAttachment(
                initial: MarginState(), observesChanges: true, allowsCenteredContent: true,
                restore: { scroll, original in
                    var state = original
                    state.apply(to: scroll)
                }
            ) { scroll, marker, state in
                if !contentEdges.isEmpty && viewport != marker.bounds.size {
                    viewport = marker.bounds.size
                }
                state.apply(to: scroll, contentEdges: contentEdges, indicatorEdges: indicatorEdges, insets: insets)
            })
    }
}

public extension View {
    func contentMargins(
        _ edges: Edge.Set = .all, _ insets: EdgeInsets, for placement: ContentMarginPlacement = .automatic
    ) -> some View {
        scrollMargins(edges, insets, placement)
    }

    func contentMargins(
        _ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic
    ) -> some View {
        scrollMargins(edges, length.map { EdgeInsets(top: $0, leading: $0, bottom: $0, trailing: $0) }, placement)
    }

    func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View {
        contentMargins(.all, length, for: placement)
    }

    private func scrollMargins(_ edges: Edge.Set, _ insets: EdgeInsets?, _ placement: ContentMarginPlacement) -> some View {
        modifier(ScrollMargins(edges: edges, insets: insets, placement: placement))
    }
}
