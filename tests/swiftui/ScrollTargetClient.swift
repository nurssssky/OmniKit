import SwiftUI
import UIKit

private final class TargetLog {
    var rows: [[Int]] = []
    var columns: [[String]] = []
    var otherIDs: [[String]] = []
}

extension SwiftUIClient {
    @MainActor
    static func verifyScrollTargets() {
        let log = TargetLog()
        let original = [1, 2, 3, 4, 5, 6]
        func fixture(_ ids: [Int], enabled: Bool = true) -> some View {
            HStack(spacing: 20) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(ids, id: \.self) { _ in
                            Color.red.frame(width: 120, height: 50)
                        }
                    }
                    .scrollTargetLayout(isEnabled: enabled)
                }
                .frame(width: 120, height: 100)
                .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.5) { log.rows.append($0) }
                .onScrollTargetVisibilityChange(idType: String.self) { log.otherIDs.append($0) }

                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(["a", "b", "c", "d", "e", "f"], id: \.self) { _ in
                            Color.blue.frame(width: 50, height: 100)
                        }
                    }
                    .scrollTargetLayout()
                }
                .frame(width: 110, height: 100)
                .onScrollTargetVisibilityChange(idType: String.self, threshold: 1) { log.columns.append($0) }
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 150))
        let host = UIHostingController(rootView: fixture(original))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            runFrames(for: 0.09)
        }
        flush()
        let scrolls = host.view.subviews.compactMap { $0 as? UIScrollView }.sorted { $0.frame.minX < $1.frame.minX }
        precondition(scrolls.count == 2 && scrolls[0].contentSize.height == 300)
        precondition(log.rows.last == [1, 2] && log.columns.last == ["a", "b"], "rows=\(log.rows), cols=\(log.columns)")
        let rows = scrolls[0]
        let columns = scrolls[1]
        rows.setContentOffset(CGPoint(x: 0, y: 25), animated: false)
        flush()
        precondition(log.rows.last == [1, 2, 3])
        rows.setContentOffset(CGPoint(x: 0, y: 26), animated: false)
        flush()
        precondition(log.rows.last == [2, 3])
        let count = log.rows.count
        rows.setContentOffset(CGPoint(x: 0, y: 27), animated: false)
        columns.setContentOffset(CGPoint(x: 1, y: 0), animated: false)
        flush()
        precondition(log.rows.count == count && log.columns.last == ["b"])
        rows.setContentOffset(CGPoint(x: 0, y: 100), animated: false)
        columns.setContentOffset(CGPoint(x: 120, y: 0), animated: false)
        flush()
        precondition(log.rows.last == [3, 4] && log.columns.last == ["c", "d"])
        let replacement = [1, 2, 9, 8, 7, 6]
        host.rootView = fixture(replacement)
        flush()
        precondition(log.rows.last == [9, 8] && rows.contentOffset.y == 100)
        host.rootView = fixture(replacement, enabled: false)
        flush()
        precondition(log.rows.last == [] && log.columns.last == ["c", "d"])
        host.rootView = fixture(replacement)
        flush()
        precondition(log.rows.last == [9, 8] && log.otherIDs.allSatisfy(\.isEmpty))
        host.view.removeFromSuperview()
        print("SWIFTUI_TARGETS_PASS threshold=25,26 rows=9,8 lazy=c,d disabled=empty type=filtered dedup=true")
    }
}

private final class BehaviorLog {
    var origins: [CGFloat] = []
    var candidates: [[CGFloat]] = []
    var viewports: [CGSize] = []
}

private struct RecordedBehavior: ScrollTargetBehavior {
    let log: BehaviorLog

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        precondition(context.contentSize == CGSize(width: 120, height: 400))
        precondition(context.axes.contains(.vertical) && !context.axes.contains(.horizontal))
        precondition(context.velocity == .zero && context.horizontalSizeClass == .compact)
        log.origins.append(context.originalTarget.rect.minY)
        log.viewports.append(context.containerSize)
        var page = target
        page.rect.origin.y = 179
        PagingScrollTargetBehavior().updateTarget(&page, context: context)
        var candidates = [page.rect.minY]
        for limit in [ViewAlignedScrollTargetBehavior.LimitBehavior.alwaysByOne, .alwaysByFew, .never] {
            var next = target
            next.rect.origin.y = 179
            ViewAlignedScrollTargetBehavior(limitBehavior: limit).updateTarget(&next, context: context)
            candidates.append(next.rect.minY)
        }
        log.candidates.append(candidates)
        target.rect.origin.y = candidates[1]
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyScrollBehavior() {
        let log = BehaviorLog()
        func fixture(height: CGFloat) -> some View {
            HStack(spacing: 20) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<8) { _ in Color.green.frame(width: 120, height: 50) }
                    }
                    .scrollTargetLayout()
                }
                .frame(width: 120, height: height)
                .scrollTargetBehavior(RecordedBehavior(log: log))
                .environment(\.horizontalSizeClass, .compact)
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(0..<4) { _ in Color.purple.frame(width: 100, height: 70) }
                    }
                    .scrollTargetLayout()
                }
                .frame(width: 100, height: 70)
                .scrollTargetBehavior(.paging)
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 180))
        let host = UIHostingController(rootView: fixture(height: 100))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            runFrames(for: 0.10)
        }
        flush()
        let scrolls = host.view.subviews.compactMap { $0 as? UIScrollView }.sorted { $0.frame.minX < $1.frame.minX }
        precondition(scrolls.count == 2 && !scrolls[0].isPagingEnabled && scrolls[1].isPagingEnabled)
        precondition(log.origins == [0] && log.candidates == [[200, 50, 150, 200]], "initial=\(log.origins) targets=\(log.candidates)")
        precondition(scrolls[0].contentOffset.y == 50)
        let delegate = scrolls[0].delegate
        host.rootView = fixture(height: 120)
        flush()
        precondition(log.viewports.map(\.height) == [100, 120])
        precondition(log.origins == [0, 50] && log.candidates.last == [120, 100, 200, 200],
                     "updated=\(log.origins) targets=\(log.candidates)")
        precondition(scrolls[0].contentOffset.y == 100 && scrolls[0].delegate === delegate)
        host.view.removeFromSuperview()
        runFrames(for: 0.06)
        precondition(!scrolls[1].isPagingEnabled)
        print("SWIFTUI_SNAP_PASS page=200 one=50 few=150 unrestricted=200 resize=100 delegate=preserved paging=restored")
    }
}
