import Foundation
import SwiftUI
import UIKit

private final class TargetLog {
    var rows: [[Int]] = []
    var columns: [[String]] = []
    var otherIDs: [[String]] = []
}

private enum OwnedTargetCellID: Hashable {
    case row(Int)
    case column(String)
}

// Native public UIKit geometry witness, independent of the provider's target
// anchors, PreferenceKey, CGRect.isVisible, or visibility delivery state.
// A background marker occupies the same fixed-size cell without drawing or
// changing its layout. Nothing is inspected outside the fixture hierarchy.
private final class OwnedTargetCellMarker: UIView {
    var cellID: OwnedTargetCellID?
}

private struct OwnedTargetCellProbe: UIViewRepresentable {
    let id: OwnedTargetCellID

    func makeUIView(context: Context) -> OwnedTargetCellMarker {
        let marker = OwnedTargetCellMarker(frame: .zero)
        marker.isUserInteractionEnabled = false
        marker.backgroundColor = .clear
        marker.accessibilityElementsHidden = true
        marker.cellID = id
        return marker
    }

    func updateUIView(_ uiView: OwnedTargetCellMarker, context: Context) {
        uiView.cellID = id
    }
}

private struct NativeTargetGeometry: Equatable {
    let rowViewport: CGRect
    let columnViewport: CGRect
    let rowIDs: [Int]
    let columnIDs: [String]
}

extension SwiftUIClient {
    @MainActor
    static func verifyScrollTargets() {
        let log = TargetLog()
        let original = [1, 2, 3, 4, 5, 6]
        let columnIDs = ["a", "b", "c", "d", "e", "f"]
        func fixture(_ ids: [Int], enabled: Bool = true) -> some View {
            HStack(spacing: 20) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(ids, id: \.self) { id in
                            Color.red.frame(width: 120, height: 50)
                                .background(OwnedTargetCellProbe(id: .row(id)))
                        }
                    }
                    .scrollTargetLayout(isEnabled: enabled)
                }
                .frame(width: 120, height: 100)
                .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.5) { log.rows.append($0) }
                .onScrollTargetVisibilityChange(idType: String.self) { log.otherIDs.append($0) }

                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(columnIDs, id: \.self) { id in
                            Color.blue.frame(width: 50, height: 100)
                                .background(OwnedTargetCellProbe(id: .column(id)))
                        }
                    }
                    .scrollTargetLayout()
                }
                .frame(width: 110, height: 100)
                .onScrollTargetVisibilityChange(idType: String.self, threshold: 1) { log.columns.append($0) }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 150))
        let host = UIHostingController(rootView: fixture(original))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        defer { host.view.removeFromSuperview() }

        // Separate native geometry prerequisites from provider callback
        // readiness. Never wait for expected IDs as evidence of geometry.
        func descendants<T: UIView>(_ root: UIView, _ type: T.Type) -> [T] {
            let current = root as? T
            return (current.map { [$0] } ?? []) + root.subviews.flatMap { descendants($0, type) }
        }
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= 0.01 }
        func equal(_ a: CGRect, _ b: CGRect) -> Bool {
            near(a.minX, b.minX) && near(a.minY, b.minY) && near(a.width, b.width) && near(a.height, b.height)
        }
        func coverage(_ rect: CGRect, in viewport: CGRect) -> CGFloat {
            // Deliberately do not call production CGRect.isVisible.
            let width = max(0, min(rect.maxX, viewport.maxX) - max(rect.minX, viewport.minX))
            let height = max(0, min(rect.maxY, viewport.maxY) - max(rect.minY, viewport.minY))
            guard rect.width > 0 && rect.height > 0 else { return 0 }
            return width * height / (rect.width * rect.height)
        }
        func emit(_ line: String) {
            FileHandle.standardOutput.write(Data((line + "\n").utf8))
        }
        var rows: UIScrollView?, columns: UIScrollView?
        func geometry(ids: [Int], y: CGFloat, x: CGFloat) -> NativeTargetGeometry? {
            let matches = descendants(host.view, UIScrollView.self)
            guard matches.count == 2,
                  let left = matches.first(where: { $0.bounds.width == 120 && $0.contentSize.height == 300 }),
                  let right = matches.first(where: { $0.bounds.width == 110 && $0.contentSize.height == 100 }),
                  left !== right else { return nil }
            if rows == nil { rows = left; columns = right }
            guard rows === left, columns === right,
                  left.window === window, right.window === window,
                  !left.isDragging, !left.isDecelerating, !right.isDragging, !right.isDecelerating,
                  left.contentSize == CGSize(width: 120, height: 300),
                  right.contentSize == CGSize(width: 350, height: 100),
                  left.adjustedContentInset == .zero, right.adjustedContentInset == .zero,
                  equal(left.bounds, CGRect(x: 0, y: y, width: 120, height: 100)),
                  equal(right.bounds, CGRect(x: x, y: 0, width: 110, height: 100)) else { return nil }

            let expectedRows = Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
                (OwnedTargetCellID.row(id), CGRect(x: 0, y: index * 50, width: 120, height: 50))
            })
            let expectedColumns = Dictionary(uniqueKeysWithValues: columnIDs.enumerated().map { index, id in
                (OwnedTargetCellID.column(id), CGRect(x: index * 60, y: 0, width: 50, height: 100))
            })
            func measured(_ scroll: UIScrollView, declared: [OwnedTargetCellID: CGRect], threshold: CGFloat) -> Set<OwnedTargetCellID>? {
                var actual: [OwnedTargetCellID: CGRect] = [:]
                for marker in descendants(scroll, OwnedTargetCellMarker.self) {
                    guard marker.window === window, let id = marker.cellID, let expected = declared[id],
                          actual[id] == nil else { return nil }
                    let rect = marker.convert(marker.bounds, to: scroll)
                    guard equal(rect, expected) else { return nil }
                    actual[id] = rect
                }
                let expectedVisible = Set(declared.compactMap { id, rect in
                    coverage(rect, in: scroll.bounds) >= threshold ? id : nil
                })
                let measuredVisible = Set(actual.compactMap { id, rect in
                    coverage(rect, in: scroll.bounds) >= threshold ? id : nil
                })
                // Lazy offscreen rows need not be instantiated. Every expected
                // visible target must actually have a native geometry witness;
                // an absent marker or alternate region cannot produce PASS.
                guard !expectedVisible.isEmpty, measuredVisible == expectedVisible else { return nil }
                return measuredVisible
            }
            guard let visibleRows = measured(left, declared: expectedRows, threshold: 0.5),
                  let visibleColumns = measured(right, declared: expectedColumns, threshold: 1) else { return nil }
            return NativeTargetGeometry(rowViewport: left.bounds, columnViewport: right.bounds,
                rowIDs: ids.filter { visibleRows.contains(.row($0)) },
                columnIDs: columnIDs.filter { visibleColumns.contains(.column($0)) })
        }
        func tick() {
            host.view.layoutIfNeeded()
            runFrames(for: 0.025)
            host.view.layoutIfNeeded()
        }
        func nativeDescription() -> String {
            descendants(host.view, UIScrollView.self).map { scroll in
                let probes = descendants(scroll, OwnedTargetCellMarker.self).map {
                    "\(String(describing: $0.cellID)):\($0.convert($0.bounds, to: scroll))"
                }
                return "bounds=\(scroll.bounds) content=\(scroll.contentSize) insets=\(scroll.adjustedContentInset) probes=\(probes)"
            }.joined(separator: "; ")
        }
        func stage(_ label: String, ids: [Int] = original, y: CGFloat, x: CGFloat,
                   visibleRows: [Int], visibleColumns: [String], enabled: Bool = true) {
            var stable: NativeTargetGeometry?
            var sameCount = 0
            let geometryDeadline = ProcessInfo.processInfo.systemUptime + 3
            repeat {
                tick()
                if let observed = geometry(ids: ids, y: y, x: x) {
                    sameCount = stable == observed ? sameCount + 1 : 1
                    stable = observed
                    if sameCount >= 2 { break }
                } else { sameCount = 0; stable = nil }
            } while ProcessInfo.processInfo.systemUptime < geometryDeadline
            guard sameCount >= 2, let observed = stable else {
                preconditionFailure("INCONCLUSIVE owned target geometry unavailable: \(label), \(nativeDescription())")
            }
            precondition(observed.rowIDs == visibleRows && observed.columnIDs == visibleColumns,
                         "INCONCLUSIVE declared threshold differs from actual target geometry: \(label) \(observed)")
            emit("SWIFTUI_TARGET_GEOMETRY_READY stage=\(label) rows=\(observed.rowIDs) columns=\(observed.columnIDs) rowViewport=\(observed.rowViewport) columnViewport=\(observed.columnViewport)")

            let expectedRows = enabled ? observed.rowIDs : []
            var callbackCount = 0
            let deadline = ProcessInfo.processInfo.systemUptime + 3
            repeat {
                tick()
                if geometry(ids: ids, y: y, x: x) == observed,
                   log.rows.last == expectedRows, log.columns.last == observed.columnIDs,
                   !log.otherIDs.isEmpty, log.otherIDs.allSatisfy(\.isEmpty) {
                    callbackCount += 1
                    if callbackCount >= 2 {
                        emit("SWIFTUI_TARGET_CALLBACK_PASS stage=\(label) rows=\(expectedRows) columns=\(observed.columnIDs)")
                        return
                    }
                } else { callbackCount = 0 }
            } while ProcessInfo.processInfo.systemUptime < deadline
            preconditionFailure("Owned target callback did not settle: \(label) geometryStable=\(geometry(ids: ids, y: y, x: x) == observed) rows=\(log.rows) columns=\(log.columns) otherIDs=\(log.otherIDs)")
        }

        stage("initial", y: 0, x: 0, visibleRows: [1, 2], visibleColumns: ["a", "b"])
        let rowScroll = rows!, columnScroll = columns!
        let initialColumns = log.columns.count
        rowScroll.setContentOffset(CGPoint(x: 0, y: 25), animated: false)
        stage("half", y: 25, x: 0, visibleRows: [1, 2, 3], visibleColumns: ["a", "b"])
        rowScroll.setContentOffset(CGPoint(x: 0, y: 26), animated: false)
        stage("below-half", y: 26, x: 0, visibleRows: [2, 3], visibleColumns: ["a", "b"])
        precondition(log.columns.count == initialColumns, "Sibling horizontal callback repeated on vertical motion")
        let count = log.rows.count
        rowScroll.setContentOffset(CGPoint(x: 0, y: 27), animated: false)
        columnScroll.setContentOffset(CGPoint(x: 1, y: 0), animated: false)
        stage("dedup-and-full", y: 27, x: 1, visibleRows: [2, 3], visibleColumns: ["b"])
        precondition(log.rows.count == count, "Same measured visible rows must not redeliver")
        rowScroll.setContentOffset(CGPoint(x: 0, y: 100), animated: false)
        columnScroll.setContentOffset(CGPoint(x: 120, y: 0), animated: false)
        stage("scrolled", y: 100, x: 120, visibleRows: [3, 4], visibleColumns: ["c", "d"])
        let replacement = [1, 2, 9, 8, 7, 6]
        let siblingCount = log.columns.count
        host.rootView = fixture(replacement)
        host.view.setNeedsLayout()
        stage("replaced", ids: replacement, y: 100, x: 120, visibleRows: [9, 8], visibleColumns: ["c", "d"])
        host.rootView = fixture(replacement, enabled: false)
        host.view.setNeedsLayout()
        // Actual native cells remain visible; only the declared targets are disabled.
        stage("disabled", ids: replacement, y: 100, x: 120, visibleRows: [9, 8], visibleColumns: ["c", "d"], enabled: false)
        host.rootView = fixture(replacement)
        host.view.setNeedsLayout()
        stage("reenabled", ids: replacement, y: 100, x: 120, visibleRows: [9, 8], visibleColumns: ["c", "d"])
        precondition(log.columns.count == siblingCount, "Sibling horizontal callback repeated on target replacement/disable")
        precondition(!log.otherIDs.isEmpty && log.otherIDs.allSatisfy(\.isEmpty))
        emit("SWIFTUI_TARGET_NATIVE_GEOMETRY_PASS viewport=actual cells=measured half=25,26 full=1 replacement=stable disabled=geometry-preserved sibling=isolated")
        emit("SWIFTUI_TARGETS_PASS threshold=25,26 rows=9,8 lazy=c,d disabled=empty type=filtered dedup=true")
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
