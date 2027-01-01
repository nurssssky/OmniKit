import SwiftUI
import UIKit

extension SwiftUIClient {
    static func verifyScrollValues() {
        var position = ScrollPosition(id: 12, anchor: .center)
        let copy = position
        precondition(position.viewID(type: Int.self) == 12 && position.viewID(type: String.self) == nil)
        precondition(position.viewID as? Int == 12 && position.edge == nil && position.point == nil)
        position.scrollTo(x: 8)
        precondition(position == ScrollPosition(idType: Int.self, x: 8))
        position.scrollTo(y: 9)
        precondition(position == ScrollPosition(idType: Int.self, y: 9))
        position.scrollTo(x: 8, y: 9)
        precondition(position == ScrollPosition(idType: Int.self, x: 8, y: 9))
        precondition(position.point == CGPoint(x: 8, y: 9) && position.viewID == nil)
        precondition(position == ScrollPosition(idType: Int.self, point: CGPoint(x: 8, y: 9)))
        position.scrollTo(point: CGPoint(x: 7, y: 6))
        precondition(position.point == CGPoint(x: 7, y: 6))
        position.scrollTo(edge: .bottom)
        precondition(position.edge == .bottom && position.point == nil)
        position.isPositionedByUser = true
        precondition(position.edge == nil && position.point == nil && position.viewID == nil)
        position.scrollTo(id: 12, anchor: .center)
        precondition(position == copy && !position.isPositionedByUser)
        position.scrollTo(id: 12, anchor: .top)
        precondition(position != copy)

        var geometry = ScrollGeometry(contentOffset: CGPoint(x: 0, y: -10),
                                      contentSize: CGSize(width: 80, height: 240),
                                      contentInsets: EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0),
                                      containerSize: CGSize(width: 80, height: 100))
        precondition(geometry.bounds.minY == -10 && geometry.visibleRect.height == 90)
        geometry.contentOffset = CGPoint(x: 0, y: 200)
        precondition(geometry.visibleRect.height == 40 && geometry.contentInsets.top == 10)
        geometry.containerSize.height = 30
        geometry.contentSize.width = 100
        precondition(geometry.visibleRect.size == CGSize(width: 80, height: 30))
        precondition(!ScrollPhase.idle.isScrolling && ScrollPhase.decelerating.isScrolling)
        print("SWIFTUI_SCROLL_VALUES_PASS typedID=ok copy=independent point=ok edges=ok visibleRect=clipped")
    }

    @MainActor
    static func verifyScrollAnchors() {
        func fixture(height: CGFloat) -> some View {
            HStack(spacing: 20) {
                ScrollView { Color.red.frame(width: 100, height: height) }
                    .frame(width: 100, height: 100)
                    .defaultScrollAnchor(.bottom, for: .initialOffset)
                    .defaultScrollAnchor(.bottom, for: .sizeChanges)
                ScrollView { Color.blue.frame(width: 100, height: height) }
                    .frame(width: 100, height: 100)
                    .defaultScrollAnchor(.center)
                    .scrollClipDisabled()
            }
        }
        let host = UIHostingController(rootView: fixture(height: 300))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        }
        flush()
        let scrolls = host.view.subviews.compactMap { $0 as? UIScrollView }.sorted { $0.frame.minX < $1.frame.minX }
        precondition(scrolls.count == 2)
        precondition(scrolls[0].clipsToBounds && !scrolls[1].clipsToBounds)
        precondition(scrolls.map { $0.contentOffset.y } == [200, 100])
        host.rootView = fixture(height: 380)
        flush()
        precondition(scrolls.map { $0.contentOffset.y } == [280, 140])
        host.view.removeFromSuperview()
        flush()
        precondition(scrolls.allSatisfy(\.clipsToBounds))

        let short = ScrollView { Color.red.frame(width: 100, height: 60) }
            .frame(width: 100, height: 100)
            .defaultScrollAnchor(.center, for: .alignment)
        let aligned = UIHostingController(rootView: short)
        window.addSubview(aligned.view)
        aligned.view.frame = window.bounds
        aligned.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        let single = aligned.view.subviews.compactMap { $0 as? UIScrollView }.first
        precondition(single?.contentInset.top == 20)
        aligned.view.removeFromSuperview()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        precondition(single?.contentInset.top == 0)
        print("SWIFTUI_ANCHOR_PASS siblings=independent bottom=200,280 center=100,140 shortInset=20")
    }

    @MainActor
    static func verifyHostedScroll() {
        var changes: [CGPoint] = []
        var phases: [ScrollPhase] = []
        var visibility: [Bool] = []
        func fixture(_ position: ScrollPosition) -> some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.red.frame(width: 120, height: 70)
                        .onScrollVisibilityChange(threshold: 0.5) { visible in visibility.append(visible) }
                    ForEach(1..<6) { index in
                        Color.blue.frame(width: 120, height: 70).id(index)
                    }
                }
            }
            .frame(width: 120, height: 100)
            .scrollClipDisabled()
            .scrollIndicatorsFlash(onAppear: true)
            .scrollIndicatorsFlash(trigger: position)
            .scrollPosition(.constant(position))
            .onScrollGeometryChange(for: CGPoint.self) { geometry in
                precondition(geometry.containerSize == CGSize(width: 120, height: 100))
                precondition(geometry.contentSize == CGSize(width: 120, height: 420))
                return geometry.contentOffset
            } action: { _, next in changes.append(next) }
            .onScrollPhaseChange { _, phase, context in
                precondition(context.geometry.containerSize.height == 100)
                precondition(context.velocity == nil)
                phases.append(phase)
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        var request = ScrollPosition(idType: Int.self)
        let host = UIHostingController(rootView: fixture(request))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.13))
        }
        flush()
        guard let scroll = host.view.subviews.compactMap({ $0 as? UIScrollView }).first else {
            preconditionFailure("Missing hosted scroll view")
        }
        precondition(!scroll.clipsToBounds && visibility == [true] && changes.isEmpty)
        scroll.setContentOffset(CGPoint(x: 0, y: 35), animated: false)
        flush()
        precondition(visibility == [true] && changes.map(\.y) == [35])
        precondition(phases == [.animating, .idle])
        scroll.setContentOffset(CGPoint(x: 0, y: 36), animated: false)
        flush()
        precondition(visibility == [true, false] && changes.map(\.y) == [35, 36])
        request.scrollTo(y: 120)
        host.rootView = fixture(request)
        flush()
        precondition(scroll.contentOffset.y == 120)
        request.scrollTo(edge: .bottom)
        host.rootView = fixture(request)
        flush()
        precondition(scroll.contentOffset.y == 320)
        request.scrollTo(id: 2, anchor: .top)
        host.rootView = fixture(request)
        flush()
        precondition(scroll.contentOffset.y == 140)
        request.scrollTo(point: CGPoint(x: 500, y: -100))
        host.rootView = fixture(request)
        flush()
        precondition(scroll.contentOffset == .zero && visibility == [true, false, true])
        print("SWIFTUI_SCROLL_HOST_PASS viewport=120x100 content=120x420 threshold=35/36 y=120 bottom=320 id=140 clamp=0")
        host.view.removeFromSuperview()
        let previousChanges = changes
        let previousPhases = phases
        scroll.setContentOffset(CGPoint(x: 0, y: 120), animated: false)
        flush()
        precondition(visibility == [true, false, true, false])
        precondition(scroll.clipsToBounds && changes == previousChanges && phases == previousPhases)
        window.addSubview(host.view)
        flush()
        precondition(!scroll.clipsToBounds)
        host.view.removeFromSuperview()
        print("SWIFTUI_DETACH_PASS clip=restored insets=restored callbacks=stopped reattach=ok")
    }
}
