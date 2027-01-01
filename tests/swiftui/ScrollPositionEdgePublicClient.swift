import Combine
import Foundation
import SwiftUI
import UIKit

private enum EdgeFixtureAxis: Equatable { case vertical, horizontal }

// Emit each completed stage before a later native precondition aborts. These
// lines describe actual measurements; a subset is never the aggregate PASS.
private func edgeFixtureLog(_ line: String) {
    FileHandle.standardOutput.write(Data((line + "\n").utf8))
}

private final class EdgePositionOwner: ObservableObject {
    @Published var length: CGFloat
    @Published var viewport: CGFloat
    @Published var direction: LayoutDirection = .leftToRight
    @Published var declaredMargins = EdgeInsets()
    @Published var request: ScrollPosition
    var adapterWrites: [ScrollPosition] = []

    init(length: CGFloat, viewport: CGFloat, edge: Edge) {
        self.length = length
        self.viewport = viewport
        request = ScrollPosition(idType: Int.self, edge: edge)
    }

    var binding: Binding<ScrollPosition> {
        Binding(get: { self.request }, set: {
            self.adapterWrites.append($0)
            self.request = $0
        })
    }

    func choose(_ edge: Edge) {
        var value = request
        value.scrollTo(edge: edge)
        request = value
    }

    func choose(y: CGFloat) {
        var value = request
        value.scrollTo(y: y)
        request = value
    }

    // Public, documented caller control of user ownership. This does not
    // manufacture a drag, gesture, touch, deceleration or system event.
    func markUserOwned() {
        var value = request
        value.isPositionedByUser = true
        request = value
    }
}

private struct OwnedEdgePositionView: View {
    @ObservedObject var owner: EdgePositionOwner
    let axis: EdgeFixtureAxis
    let usesDeclaredMargins: Bool

    private var scroll: some View {
        let vertical = axis == .vertical
        return ScrollView(vertical ? .vertical : .horizontal) {
            Color.orange.frame(width: vertical ? 120 : owner.length,
                               height: vertical ? owner.length : 100)
        }
        .frame(width: vertical ? 120 : owner.viewport,
               height: vertical ? owner.viewport : 100)
    }

    @ViewBuilder var body: some View {
        if usesDeclaredMargins {
            // SwiftUI owns its native scroll's transient contentInset. A
            // one-time UIKit setter can be reset at the next layout. Use
            // the actual public modifier that owns declared margins instead.
            scroll.contentMargins(.all, owner.declaredMargins, for: .scrollContent)
                .scrollPosition(owner.binding)
                .environment(\.layoutDirection, owner.direction)
        } else {
            scroll.scrollPosition(owner.binding)
                .environment(\.layoutDirection, owner.direction)
        }
    }
}

@MainActor
private final class EdgePositionHarness {
    let owner: EdgePositionOwner
    let axis: EdgeFixtureAxis
    let window: UIWindow
    let host: UIHostingController<OwnedEdgePositionView>
    private(set) var scroll: UIScrollView?

    init(axis: EdgeFixtureAxis, length: CGFloat, viewport: CGFloat, edge: Edge,
         usesDeclaredMargins: Bool = false) {
        self.axis = axis
        owner = EdgePositionOwner(length: length, viewport: viewport, edge: edge)
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 260))
        host = UIHostingController(rootView: OwnedEdgePositionView(owner: owner, axis: axis,
                                                                    usesDeclaredMargins: usesDeclaredMargins))
        window.addSubview(host.view)
        host.view.frame = window.bounds
    }

    func close() { host.view.removeFromSuperview() }

    // Inspect only the owned hosted view's descendants, never a global
    // window or another app. The typed modifier must retain this scroll.
    private func descendants(in view: UIView) -> [UIScrollView] {
        let current = view as? UIScrollView
        return (current.map { [$0] } ?? []) + view.subviews.flatMap { descendants(in: $0) }
    }

    private func close(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= 1 }
    private var vertical: Bool { axis == .vertical }
    var coordinate: CGFloat {
        guard let scroll else { return .nan }
        return vertical ? scroll.contentOffset.y : scroll.contentOffset.x
    }

    // Independent public UIKit geometry oracle. No call to the provider's
    // omniOffsetLimits, edgeOffset, ScrollPositionDelivery or private state.
    private var limits: (lower: CGFloat, upper: CGFloat) {
        guard let scroll else { preconditionFailure("Missing owned scroll") }
        let inset = scroll.adjustedContentInset
        let lower = vertical ? -inset.top : -inset.left
        let size = vertical ? scroll.contentSize.height : scroll.contentSize.width
        let bounds = vertical ? scroll.bounds.height : scroll.bounds.width
        let endInset = vertical ? inset.bottom : inset.right
        return (lower, max(lower, size + endInset - bounds))
    }

    private func expected(_ edge: Edge) -> CGFloat {
        guard let scroll else { preconditionFailure("Missing owned scroll") }
        let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        switch edge {
        case .top: precondition(vertical); return limits.lower
        case .bottom: precondition(vertical); return limits.upper
        case .leading: precondition(!vertical); return rtl ? limits.upper : limits.lower
        case .trailing: precondition(!vertical); return rtl ? limits.lower : limits.upper
        }
    }

    private func geometryReady() -> Bool {
        guard let scroll else { return false }
        let owned = descendants(in: host.view)
        return owned.count == 1 && owned.first === scroll &&
            scroll.window === window && !scroll.isDragging && !scroll.isDecelerating &&
            close(vertical ? scroll.bounds.height : scroll.bounds.width, owner.viewport) &&
            close(vertical ? scroll.contentSize.height : scroll.contentSize.width, owner.length)
    }

    private func wait(_ label: String, until ready: () -> Bool) {
        var stable = 0
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        repeat {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.025))
            host.view.layoutIfNeeded()
            if ready() {
                stable += 1
                if stable >= 3 { return }
            } else {
                stable = 0
            }
        } while ProcessInfo.processInfo.systemUptime < deadline
        preconditionFailure("Owned scroll \(label) did not settle: content=\(String(describing: scroll?.contentSize)) viewport=\(String(describing: scroll?.bounds.size)) rawInset=\(String(describing: scroll?.contentInset)) adjustedInset=\(String(describing: scroll?.adjustedContentInset)) direction=\(String(describing: scroll?.effectiveUserInterfaceLayoutDirection.rawValue)) offset=\(coordinate) requestEdge=\(String(describing: owner.request.edge)) user=\(owner.request.isPositionedByUser) writes=\(owner.adapterWrites.count)")
    }

    func mount(edge: Edge) {
        wait("initial unique mounted scroll") {
            let owned = descendants(in: host.view)
            if scroll == nil && owned.count == 1 { scroll = owned[0] }
            return geometryReady()
        }
        requireEdge(edge, "initial configured edge")
        // Initial actual adjusted insets are part of the native oracle.
        // No pure safe-area/adjustment-only observer delivery is assumed.
    }

    func requireEdge(_ edge: Edge, _ label: String, inset: UIEdgeInsets? = nil,
                     direction: UIUserInterfaceLayoutDirection? = nil) {
        wait(label) {
            guard self.geometryReady(), let scroll = self.scroll,
                  self.owner.request.edge == edge && !self.owner.request.isPositionedByUser else { return false }
            if let inset, scroll.adjustedContentInset != inset { return false }
            if let direction, scroll.effectiveUserInterfaceLayoutDirection != direction { return false }
            return self.close(self.coordinate, self.expected(edge))
        }
        precondition(owner.adapterWrites.isEmpty, "\(label): adapter unexpectedly changed owner Binding")
    }

    func choose(_ edge: Edge, _ label: String) {
        owner.choose(edge)
        host.view.setNeedsLayout()
        requireEdge(edge, label)
    }

    func grow(_ length: CGFloat, edge: Edge, label: String) {
        let request = owner.request
        owner.length = length
        host.view.setNeedsLayout()
        requireEdge(edge, label)
        precondition(owner.request == request, "\(label): geometry changed the owner command")
    }

    func resize(_ viewport: CGFloat, edge: Edge, label: String) {
        let request = owner.request
        owner.viewport = viewport
        host.view.setNeedsLayout()
        requireEdge(edge, label)
        precondition(owner.request == request, "\(label): viewport changed the owner command")
    }

    func setDeclaredMargins(_ margins: EdgeInsets, edge: Edge, label: String) {
        let request = owner.request
        let scroll = self.scroll!
        let beforeRaw = scroll.contentInset
        let beforeAdjusted = scroll.adjustedContentInset
        let beforeSize = scroll.contentSize, beforeViewport = scroll.bounds.size
        let direction = scroll.effectiveUserInterfaceLayoutDirection
        let rtl = direction == .rightToLeft
        let beforeEndpoint = expected(edge)
        let requestedRaw = UIEdgeInsets(top: margins.top,
                                       left: rtl ? margins.trailing : margins.leading,
                                       bottom: margins.bottom,
                                       right: rtl ? margins.leading : margins.trailing)
        precondition(beforeRaw != requestedRaw, "Expected a changed public margin request")
        precondition(abs(coordinate - beforeEndpoint) > 10,
                     "\(label): fixture must diverge before changing margins")
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_INSET_GEOMETRY_BEGIN label=\(label) raw=\(beforeRaw) adjusted=\(beforeAdjusted) endpoint=\(beforeEndpoint) offset=\(coordinate) requestedRaw=\(requestedRaw)")

        owner.declaredMargins = margins
        host.view.setNeedsLayout()

        // Read actual stable native geometry independently of the position
        // response. SwiftUI can reset UIKit insets while laying out the view.
        // If this prerequisite is unavailable, the resulting timeout does
        // NOT establish an edge persistence defect. Neither the fixture nor
        // the delivery helper repeatedly writes the native offset/insets.
        wait("INCONCLUSIVE fixture geometry: \(label)") {
            self.geometryReady() && self.owner.request == request &&
                scroll.contentSize == beforeSize && scroll.bounds.size == beforeViewport &&
                scroll.effectiveUserInterfaceLayoutDirection == direction &&
                scroll.contentInset == requestedRaw &&
                scroll.adjustedContentInset != beforeAdjusted &&
                abs(self.expected(edge) - beforeEndpoint) > 1
        }
        let observedAdjusted = scroll.adjustedContentInset
        let observedEndpoint = expected(edge)
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_INSET_GEOMETRY_READY label=\(label) raw=\(scroll.contentInset) adjusted=\(observedAdjusted) beforeEndpoint=\(beforeEndpoint) endpoint=\(observedEndpoint) offset=\(coordinate)")
        // Only now is the provider's final response tested. Geometry must
        // remain independently observed and stable through this assertion.
        wait("provider edge response: \(label)") {
            self.geometryReady() && self.owner.request == request &&
                scroll.contentSize == beforeSize && scroll.bounds.size == beforeViewport &&
                scroll.effectiveUserInterfaceLayoutDirection == direction &&
                scroll.contentInset == requestedRaw &&
                scroll.adjustedContentInset == observedAdjusted &&
                self.close(self.expected(edge), observedEndpoint) &&
                self.close(self.coordinate, observedEndpoint)
        }
        precondition(owner.adapterWrites.isEmpty, "\(label): adapter unexpectedly changed owner Binding")
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_INSET_RESPONSE_PASS label=\(label) endpoint=\(observedEndpoint) offset=\(coordinate)")
    }

    // Programmatic offset divergence is deliberate setup on the OWNED
    // scroll, not a user gesture. Establish it away from both edges before
    // geometry changes; otherwise UIKit might preserve a bottom edge on
    // its own and let a broken persistent request falsely pass.
    func diverge(_ coordinate: CGFloat, label: String) {
        let request = owner.request
        let scroll = self.scroll!
        precondition(coordinate > limits.lower + 10 && coordinate < limits.upper - 10,
                     "\(label): divergence must be an interior, non-edge coordinate")
        let contentSize = scroll.contentSize, viewportSize = scroll.bounds.size
        let inset = scroll.adjustedContentInset
        let oldDirection = scroll.effectiveUserInterfaceLayoutDirection
        var offset = scroll.contentOffset
        if vertical { offset.y = coordinate } else { offset.x = coordinate }
        scroll.setContentOffset(offset, animated: false)
        wait("\(label) programmatic interior offset") {
            self.geometryReady() && self.close(self.coordinate, coordinate) &&
                self.owner.request == request && scroll.contentSize == contentSize &&
                scroll.bounds.size == viewportSize && scroll.adjustedContentInset == inset &&
                scroll.effectiveUserInterfaceLayoutDirection == oldDirection
        }
        precondition(owner.adapterWrites.isEmpty, "Programmatic test offset was mislabeled as user input")
    }

    func choosePoint(y: CGFloat) {
        precondition(vertical)
        owner.choose(y: y)
        host.view.setNeedsLayout()
        wait("one-shot point command applied") {
            self.geometryReady() && self.owner.request.y == y && self.owner.request.edge == nil &&
            !self.owner.request.isPositionedByUser && self.close(self.coordinate, y)
        }
        precondition(owner.adapterWrites.isEmpty)
    }

    func growWithoutReissue(_ length: CGFloat, oldCommand: CGFloat?, label: String) {
        let request = owner.request
        owner.length = length
        host.view.setNeedsLayout()
        wait(label) {
            guard self.geometryReady(), self.owner.request == request,
                  self.coordinate > self.limits.lower + 5 && self.coordinate < self.limits.upper - 5 else {
                return false
            }
            // Point commands need not pin the original concrete offset on
            // geometry changes. Avoid claiming an exact UIKit offset after
            // resize: just verify the old command was NOT reissued.
            if let oldCommand { return !self.close(self.coordinate, oldCommand) }
            return true
        }
        precondition(owner.adapterWrites.isEmpty)
    }

    func changeToRTL(duringEdge edge: Edge, newLength: CGFloat) {
        precondition(!vertical)
        let request = owner.request
        // Explicitly calibrate the actual native effective direction used
        // by the iOS16 adapter, as well as SwiftUI's public direction.
        scroll!.semanticContentAttribute = .forceRightToLeft
        owner.direction = .rightToLeft
        owner.length = newLength
        host.view.setNeedsLayout()
        requireEdge(edge, "same requested edge after RTL and content change", direction: .rightToLeft)
        precondition(owner.request == request && owner.adapterWrites.isEmpty)
    }

    func requireLTR(edge: Edge) {
        precondition(!vertical)
        requireEdge(edge, "native LTR direction prerequisite", direction: .leftToRight)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyScrollPositionEdgePublic(mode: String = "all") {
        switch mode {
        case "vertical":
            verifyVerticalEdgePositionCore()
            verifyVerticalInsetPosition()
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_PERSISTENCE_PASS bottom=content,viewport,inset top=inset geometry_unchanged=diverged")
        case "horizontal":
            verifyHorizontalEdgePositionCore()
            verifyHorizontalInsetPosition()
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_DIRECTION_PASS LTR=leading,trailing RTL=leading,trailing geometry=adjusted")
        case "core":
            verifyVerticalEdgePositionCore()
            verifyHorizontalEdgePositionCore()
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_CORE_COMPLETE persistent=content,viewport ownership=protected direction=adjusted inset=not_verified")
        case "vertical-core": verifyVerticalEdgePositionCore()
        case "horizontal-core": verifyHorizontalEdgePositionCore()
        case "vertical-insets": verifyVerticalInsetPosition()
        case "horizontal-insets": verifyHorizontalInsetPosition()
        case "insets":
            verifyVerticalInsetPosition()
            verifyHorizontalInsetPosition()
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_INSET_COMPLETE geometry=observed response=verified")
        case "all":
            verifyVerticalEdgePositionCore()
            verifyHorizontalEdgePositionCore()
            verifyVerticalInsetPosition()
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_PERSISTENCE_PASS bottom=content,viewport,inset top=inset geometry_unchanged=diverged")
            verifyHorizontalInsetPosition()
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_DIRECTION_PASS LTR=leading,trailing RTL=leading,trailing geometry=adjusted")
            edgeFixtureLog("SWIFTUI_SCROLL_EDGE_PUBLIC_PASS persistent=geometry concrete=one_shot owner=protected direction=adjusted")
        default: preconditionFailure("Use all, vertical, horizontal, core, vertical-core, horizontal-core, insets, vertical-insets or horizontal-insets")
        }
    }

    @MainActor
    private static func verifyVerticalEdgePositionCore() {
        let h = EdgePositionHarness(axis: .vertical, length: 300, viewport: 100, edge: .bottom)
        defer { h.close() }
        h.mount(edge: .bottom)

        h.diverge(40, label: "before content growth")
        h.grow(430, edge: .bottom, label: "persistent bottom after content growth")
        h.diverge(60, label: "before viewport resize")
        h.resize(140, edge: .bottom, label: "persistent bottom after viewport resize")
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_CORE_GEOMETRY_PASS bottom=content,viewport geometry_unchanged=diverged inset=not_verified")

        h.choosePoint(y: 70)
        h.diverge(110, label: "point request not continuously reapplied")
        h.growWithoutReissue(520, oldCommand: 70, label: "point offset one-shot on content growth")
        precondition(h.owner.request.y == 70 && h.owner.request.edge == nil && !h.owner.request.isPositionedByUser)

        h.choose(.bottom, "new edge after point")
        h.owner.markUserOwned()
        precondition(h.owner.request.isPositionedByUser && h.owner.request.edge == nil &&
                     h.owner.request.point == nil && h.owner.request.viewID == nil)
        h.diverge(90, label: "public caller-set user ownership interior position")
        h.growWithoutReissue(610, oldCommand: nil, label: "user ownership prevents prior edge snap")
        precondition(h.owner.request.isPositionedByUser && h.owner.request.edge == nil)
        h.choose(.bottom, "fresh caller edge supersedes user ownership")
        h.diverge(120, label: "resumed caller edge before growth")
        h.grow(680, edge: .bottom, label: "fresh caller edge persists after growth")
        precondition(!h.owner.request.isPositionedByUser && h.owner.adapterWrites.isEmpty)
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_OWNERSHIP_PASS point=one_shot user=protected fresh_edge=resumed writes=0")
    }

    @MainActor
    private static func verifyVerticalInsetPosition() {
        let h = EdgePositionHarness(axis: .vertical, length: 430, viewport: 140, edge: .bottom,
                                    usesDeclaredMargins: true)
        defer { h.close() }
        h.mount(edge: .bottom)
        h.diverge(75, label: "before declared bottom margin")
        h.setDeclaredMargins(EdgeInsets(top: 7, leading: 0, bottom: 29, trailing: 0), edge: .bottom,
                             label: "vertical bottom")
        h.choose(.top, "explicit top command")
        h.diverge(55, label: "before declared top margin")
        h.setDeclaredMargins(EdgeInsets(top: 19, leading: 0, bottom: 29, trailing: 0), edge: .top,
                             label: "vertical top")
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_VERTICAL_INSETS_PASS bottom=observed top=observed response=verified")
    }

    @MainActor
    private static func verifyHorizontalEdgePositionCore() {
        let h = EdgePositionHarness(axis: .horizontal, length: 320, viewport: 110, edge: .leading)
        defer { h.close() }
        h.mount(edge: .leading)
        h.requireLTR(edge: .leading)
        h.diverge(35, label: "LTR leading before growth")
        h.grow(400, edge: .leading, label: "LTR leading remains physical left")
        h.choose(.trailing, "LTR trailing command")
        h.diverge(45, label: "LTR trailing before viewport resize")
        h.resize(130, edge: .trailing, label: "LTR trailing remains physical right")

        h.diverge(55, label: "LTR trailing before direction change")
        h.changeToRTL(duringEdge: .trailing, newLength: 460)
        h.choose(.leading, "RTL leading command")
        h.diverge(50, label: "RTL leading before content growth")
        h.grow(520, edge: .leading, label: "RTL leading after content growth")
        h.requireEdge(.leading, "final RTL leading", direction: .rightToLeft)
        precondition(h.owner.adapterWrites.isEmpty)
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_DIRECTION_CORE_PASS LTR=leading,trailing RTL=leading,trailing geometry=content,viewport inset=not_verified")
    }

    @MainActor
    private static func verifyHorizontalInsetPosition() {
        let h = EdgePositionHarness(axis: .horizontal, length: 400, viewport: 110, edge: .leading,
                                    usesDeclaredMargins: true)
        defer { h.close() }
        h.mount(edge: .leading)
        h.requireLTR(edge: .leading)
        h.choose(.trailing, "LTR trailing for margin verification")
        h.diverge(35, label: "LTR trailing before declared margin")
        h.setDeclaredMargins(EdgeInsets(top: 0, leading: 11, bottom: 0, trailing: 23), edge: .trailing,
                             label: "horizontal LTR trailing")
        h.diverge(55, label: "LTR trailing before direction and content change")
        h.changeToRTL(duringEdge: .trailing, newLength: 460)
        h.choose(.leading, "RTL leading for margin verification")
        h.diverge(50, label: "RTL leading before declared margin")
        h.setDeclaredMargins(EdgeInsets(top: 0, leading: 31, bottom: 0, trailing: 19), edge: .leading,
                             label: "horizontal RTL leading")
        h.requireEdge(.leading, "final RTL leading margin", direction: .rightToLeft)
        precondition(h.owner.adapterWrites.isEmpty)
        edgeFixtureLog("SWIFTUI_SCROLL_EDGE_HORIZONTAL_INSETS_PASS LTR=trailing RTL=leading response=verified")
    }
}
