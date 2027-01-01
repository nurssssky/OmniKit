import Combine
import SwiftUI
import UIKit

private enum EdgeFixtureAxis: Equatable { case vertical, horizontal }

private final class EdgePositionOwner: ObservableObject {
    @Published var length: CGFloat
    @Published var viewport: CGFloat
    @Published var direction: LayoutDirection = .leftToRight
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

    var body: some View {
        let vertical = axis == .vertical
        ScrollView(vertical ? .vertical : .horizontal) {
            Color.orange.frame(width: vertical ? 120 : owner.length,
                               height: vertical ? owner.length : 100)
        }
        .frame(width: vertical ? 120 : owner.viewport,
               height: vertical ? owner.viewport : 100)
        .scrollPosition(owner.binding)
        .environment(\.layoutDirection, owner.direction)
    }
}

@MainActor
private final class EdgePositionHarness {
    let owner: EdgePositionOwner
    let axis: EdgeFixtureAxis
    let window: UIWindow
    let host: UIHostingController<OwnedEdgePositionView>
    private(set) var scroll: UIScrollView?

    init(axis: EdgeFixtureAxis, length: CGFloat, viewport: CGFloat, edge: Edge) {
        self.axis = axis
        owner = EdgePositionOwner(length: length, viewport: viewport, edge: edge)
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 260))
        host = UIHostingController(rootView: OwnedEdgePositionView(owner: owner, axis: axis))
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
        preconditionFailure("Owned scroll \(label) did not settle: content=\(String(describing: scroll?.contentSize)) viewport=\(String(describing: scroll?.bounds.size)) inset=\(String(describing: scroll?.adjustedContentInset)) offset=\(coordinate) requestEdge=\(String(describing: owner.request.edge)) user=\(owner.request.isPositionedByUser) writes=\(owner.adapterWrites.count)")
    }

    func mount(edge: Edge) {
        wait("initial unique mounted scroll") {
            let owned = descendants(in: host.view)
            if scroll == nil && owned.count == 1 { scroll = owned[0] }
            return geometryReady()
        }
        requireEdge(edge, "initial configured edge")
        // Initial actual adjusted insets are part of the native oracle.
        // Don't demand pure safe-area/adjustment-only observer delivery:
        // actual contentInset changes below provide an observed geometry event.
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

    func setInsets(_ insets: UIEdgeInsets, edge: Edge, label: String) {
        let request = owner.request
        // Explicit public contentInset change on the owned native view
        // provides the observed geometry event; this does not assert that
        // a pure adjusted-only safe-area change triggers the attachment.
        precondition(scroll!.contentInset != insets, "Expected actual contentInset mutation")
        scroll!.contentInsetAdjustmentBehavior = .never
        scroll!.contentInset = insets
        requireEdge(edge, label, inset: insets)
        precondition(owner.request == request, "\(label): inset changed the owner command")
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

    func forceLTR(edge: Edge, insets: UIEdgeInsets) {
        precondition(!vertical && scroll!.contentInset != insets)
        // Pair the direction calibration with a real observed inset change.
        // No separate direction-only observation guarantee is asserted.
        scroll!.semanticContentAttribute = .forceLeftToRight
        scroll!.contentInsetAdjustmentBehavior = .never
        scroll!.contentInset = insets
        requireEdge(edge, "native LTR adjusted inset setup", inset: insets, direction: .leftToRight)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyScrollPositionEdgePublic(mode: String = "all") {
        switch mode {
        case "vertical": verifyVerticalEdgePosition()
        case "horizontal": verifyHorizontalEdgePosition()
        case "all":
            verifyVerticalEdgePosition()
            verifyHorizontalEdgePosition()
        default: preconditionFailure("Use all, vertical or horizontal")
        }
        if mode == "all" {
            print("SWIFTUI_SCROLL_EDGE_PUBLIC_PASS persistent=geometry concrete=one_shot owner=protected direction=adjusted")
        }
    }

    @MainActor
    private static func verifyVerticalEdgePosition() {
        let h = EdgePositionHarness(axis: .vertical, length: 300, viewport: 100, edge: .bottom)
        defer { h.close() }
        h.mount(edge: .bottom)

        h.diverge(40, label: "before content growth")
        h.grow(430, edge: .bottom, label: "persistent bottom after content growth")
        h.diverge(60, label: "before viewport resize")
        h.resize(140, edge: .bottom, label: "persistent bottom after viewport resize")
        h.diverge(75, label: "before native inset growth")
        h.setInsets(UIEdgeInsets(top: 7, left: 0, bottom: 29, right: 0), edge: .bottom,
                    label: "persistent bottom after adjusted content inset")

        h.choose(.top, "explicit top command")
        h.diverge(55, label: "before top inset change")
        h.setInsets(UIEdgeInsets(top: 19, left: 0, bottom: 29, right: 0), edge: .top,
                    label: "persistent top after adjusted content inset")
        print("SWIFTUI_SCROLL_EDGE_PERSISTENCE_PASS bottom=content,viewport,inset top=inset geometry_unchanged=diverged")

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
        print("SWIFTUI_SCROLL_EDGE_OWNERSHIP_PASS point=one_shot user=protected fresh_edge=resumed writes=0")
    }

    @MainActor
    private static func verifyHorizontalEdgePosition() {
        let h = EdgePositionHarness(axis: .horizontal, length: 320, viewport: 110, edge: .leading)
        defer { h.close() }
        h.mount(edge: .leading)
        let first = UIEdgeInsets(top: 0, left: 11, bottom: 0, right: 23)
        h.forceLTR(edge: .leading, insets: first)
        h.diverge(35, label: "LTR leading before growth")
        h.grow(400, edge: .leading, label: "LTR leading remains physical left")
        h.choose(.trailing, "LTR trailing command")
        h.diverge(45, label: "LTR trailing before viewport resize")
        h.resize(130, edge: .trailing, label: "LTR trailing remains physical right")

        h.diverge(55, label: "LTR trailing before direction change")
        h.changeToRTL(duringEdge: .trailing, newLength: 460)
        h.choose(.leading, "RTL leading command")
        h.diverge(50, label: "RTL leading before inset change")
        h.setInsets(UIEdgeInsets(top: 0, left: 19, bottom: 0, right: 31), edge: .leading,
                    label: "RTL leading remains physical right after adjusted inset")
        h.requireEdge(.leading, "final RTL leading", direction: .rightToLeft)
        precondition(h.owner.adapterWrites.isEmpty)
        print("SWIFTUI_SCROLL_EDGE_DIRECTION_PASS LTR=leading,trailing RTL=leading,trailing geometry=adjusted")
    }
}
