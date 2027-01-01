import SwiftUI

struct ScrollTargetBounds {
    let id: AnyHashable
    let bounds: Anchor<CGRect>
}

struct ScrollTargetPreference: PreferenceKey {
    static var defaultValue: [ScrollTargetBounds] { [] }

    static func reduce(value: inout [ScrollTargetBounds], nextValue: () -> [ScrollTargetBounds]) {
        value.append(contentsOf: nextValue())
    }
}

private struct MarkTargets: _VariadicView.MultiViewRoot {
    let enabled: Bool

    func body(children: _VariadicView.Children) -> some View {
        ForEach(children) { child in
            let id = child.id
            child.anchorPreference(key: ScrollTargetPreference.self, value: .bounds) { bounds in
                enabled ? [ScrollTargetBounds(id: id, bounds: bounds)] : []
            }
        }
    }
}

private func targets<V: View>(_ rows: V, enabled: Bool) -> some View {
    _VariadicView.Tree(MarkTargets(enabled: enabled)) { rows }
}

// A stack is a single child from outside. Rebuild the same native stack
// around its marked rows, preserving lazy creation, spacing and alignment.
// If an OS changes the reflected fields leave that stack alone.
private protocol TargetStack {
    func markingRows(_ enabled: Bool) -> AnyView?
}

extension VStack: TargetStack {
    fileprivate func markingRows(_ enabled: Bool) -> AnyView? {
        guard let tree = Mirror(reflecting: self).descendant("_tree")
            as? _VariadicView.Tree<_VStackLayout, Content> else { return nil }
        return AnyView(SwiftUI.VStack(alignment: tree.root.alignment, spacing: tree.root.spacing) {
            targets(tree.content, enabled: enabled)
        })
    }
}

extension HStack: TargetStack {
    fileprivate func markingRows(_ enabled: Bool) -> AnyView? {
        guard let tree = Mirror(reflecting: self).descendant("_tree")
            as? _VariadicView.Tree<_HStackLayout, Content> else { return nil }
        return AnyView(SwiftUI.HStack(alignment: tree.root.alignment, spacing: tree.root.spacing) {
            targets(tree.content, enabled: enabled)
        })
    }
}

extension LazyVStack: TargetStack {
    fileprivate func markingRows(_ enabled: Bool) -> AnyView? {
        let mirror = Mirror(reflecting: self)
        guard let layout = mirror.descendant("tree", "root", "base") as? _VStackLayout,
              let pinned = mirror.descendant("tree", "root", "pinnedViews") as? PinnedScrollableViews,
              let rows = mirror.descendant("tree", "content") as? Content else { return nil }
        return AnyView(SwiftUI.LazyVStack(alignment: layout.alignment, spacing: layout.spacing, pinnedViews: pinned) {
            targets(rows, enabled: enabled)
        })
    }
}

extension LazyHStack: TargetStack {
    fileprivate func markingRows(_ enabled: Bool) -> AnyView? {
        let mirror = Mirror(reflecting: self)
        guard let layout = mirror.descendant("tree", "root", "base") as? _HStackLayout,
              let pinned = mirror.descendant("tree", "root", "pinnedViews") as? PinnedScrollableViews,
              let rows = mirror.descendant("tree", "content") as? Content else { return nil }
        return AnyView(SwiftUI.LazyHStack(alignment: layout.alignment, spacing: layout.spacing, pinnedViews: pinned) {
            targets(rows, enabled: enabled)
        })
    }
}

public extension View {
    func scrollTargetLayout(isEnabled: Bool = true) -> some View {
        if let stack = self as? TargetStack {
            return stack.markingRows(isEnabled) ?? AnyView(self)
        }
        return AnyView(targets(self, enabled: isEnabled))
    }
}
