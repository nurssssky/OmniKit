import Foundation
import SwiftUI
import UIKit

@main
struct ScrollPositionEdgePersistenceTest {
    @MainActor
    static func main() {
        var failed: [String] = []
        var assertions = 0
        func check(_ condition: Bool, _ defect: String) {
            assertions += 1
            if !condition { failed.append(defect) }
        }
        func fixture(_ binding: Binding<ScrollPosition>) -> (HostScrollOwner, ScrollViewProxy) {
            let modified = HostContent().scrollPosition(binding)
            guard let reader = modified as? HostReader,
                  let background = reader.hostedContent as? HostBackground,
                  let attachment = background.background as? HostAttachment else {
                preconditionFailure("Owned host shape not installed")
            }
            return (attachment.owner(), reader.hostedProxy)
        }
        func offset(_ scroll: UIScrollView, _ point: CGPoint, _ name: String) {
            check(scroll.contentOffset == point, "\(name): expected \(point), got \(scroll.contentOffset)")
        }

        var position = ScrollPosition(idType: Int.self, edge: .bottom)
        let (owner, proxy) = fixture(Binding(get: { position }, set: { position = $0 }))
        let scroll = UIScrollView()
        owner.observe(scroll) // unresolved zero geometry must not consume command
        check(scroll.offsets.isEmpty, "empty initial geometry scrolled")
        scroll.contentSize = CGSize(width: 350, height: 300)
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 0, y: 200), "initial bottom")
        owner.observe(scroll)
        check(scroll.offsets.count == 1, "same geometry repeated scroll")
        scroll.contentSize.height = 500
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 0, y: 400), "bottom after content growth")
        scroll.bounds.size.height = 140
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 0, y: 360), "bottom after viewport increase")
        scroll.adjustedContentInset.bottom = 20
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 0, y: 380), "bottom after inset change")

        // A transient empty dataset must allow the same edge geometry again.
        scroll.contentSize = .zero
        owner.observe(scroll)
        scroll.contentOffset = .zero
        scroll.contentSize = CGSize(width: 350, height: 500)
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 0, y: 380), "bottom after repopulating identical geometry")

        // Preserve the orthogonal coordinate and existing two-axis RTL mapping.
        scroll.contentOffset = CGPoint(x: 45, y: 380)
        position.scrollTo(edge: .trailing)
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 250, y: 380), "trailing LTR")
        scroll.contentSize.width = 500
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 400, y: 380), "trailing LTR content growth")
        scroll.adjustedContentInset.left = 12
        scroll.effectiveUserInterfaceLayoutDirection = .rightToLeft
        owner.observe(scroll)
        offset(scroll, CGPoint(x: -12, y: 380), "trailing RTL direction change")
        position.scrollTo(edge: .leading)
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 400, y: 380), "leading RTL")
        scroll.bounds.size.width = 150
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 350, y: 380), "leading RTL viewport change")
        scroll.adjustedContentInset.right = 30
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 380, y: 380), "leading RTL inset change")

        // Point and ID are still one-shot requests, not persistent geometry
        // policies. Deliberately move current offset after their application.
        position.scrollTo(point: CGPoint(x: 50, y: 60))
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 50, y: 60), "point request")
        scroll.contentOffset = CGPoint(x: 70, y: 80)
        let writesBeforePointResize = scroll.offsets.count
        scroll.contentSize = CGSize(width: 600, height: 600)
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 70, y: 80), "point must not reapply after resize")
        check(scroll.offsets.count == writesBeforePointResize, "point resize wrote offset")
        position.scrollTo(id: 12, anchor: .top)
        owner.observe(scroll)
        scroll.contentSize.height = 700
        owner.observe(scroll)
        check(proxy.requests.count == 1 && proxy.requests.first?.0 == AnyHashable(12) && proxy.requests.first?.1 == .top, "ID must remain one-shot")

        // User interaction explicitly replaces the binding edge, and future
        // geometry changes must not fight the user's new offset.
        position.scrollTo(edge: .bottom)
        owner.observe(scroll)
        scroll.isDragging = true
        scroll.contentOffset = CGPoint(x: 70, y: 140)
        owner.observe(scroll)
        check(position.isPositionedByUser && position.edge == nil, "drag failed to take edge ownership")
        scroll.isDragging = false
        scroll.contentSize.height = 900
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 70, y: 140), "drag divergence not overridden")

        // A coalesced sample can first see the user while decelerating.
        position.scrollTo(edge: .bottom)
        owner.observe(scroll)
        scroll.isDecelerating = true
        scroll.contentOffset = CGPoint(x: 70, y: 210)
        owner.observe(scroll)
        check(position.isPositionedByUser && position.edge == nil, "decelerating user did not take persistent edge ownership")
        scroll.isDecelerating = false
        scroll.contentSize.height = 1000
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 70, y: 210), "decelerating divergence not overridden")

        // A fresh explicit command after user interaction still wins even
        // if UIKit is decelerating. An already satisfied edge is not a user
        // divergence. Top alignment then follows changes to adjusted inset.
        scroll.isDecelerating = true
        position.scrollTo(edge: .top)
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 70, y: 0), "new explicit edge while decelerating")
        owner.observe(scroll)
        check(!position.isPositionedByUser && position.edge == .top, "satisfied freshly requested edge cleared")
        scroll.isDecelerating = false
        scroll.adjustedContentInset.top = 15
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 70, y: -15), "top after inset change")
        position.isPositionedByUser = true
        scroll.contentOffset = CGPoint(x: 70, y: 230)
        scroll.contentSize.height = 1200
        owner.observe(scroll)
        offset(scroll, CGPoint(x: 70, y: 230), "explicit user-position state not overridden")

        // The tracked type is unchanged while the concrete request ID type
        // changes. An AnyHashable-only value comparison must not suppress the
        // second proxy request, because both concrete IDs are observable.
        var typedRequest = ScrollPosition()
        let (typedOwner, typedProxy) = fixture(Binding(get: { typedRequest }, set: { typedRequest = $0 }))
        let typedScroll = UIScrollView()
        typedScroll.contentSize = CGSize(width: 350, height: 300)
        typedRequest.scrollTo(id: Int(17), anchor: .center)
        typedOwner.observe(typedScroll)
        typedRequest.scrollTo(id: UInt(17), anchor: .center)
        typedOwner.observe(typedScroll)
        check(typedProxy.requests.count == 2, "concrete ID type changed but proxy request was suppressed")
        let requestsAfterTypeChange = typedProxy.requests.count
        typedOwner.observe(typedScroll)
        check(typedProxy.requests.count == requestsAfterTypeChange, "identical ID type/value repeated proxy request")

        if failed.isEmpty {
            print("SCROLL_POSITION_EDGE_PERSISTENCE_PASS assertions=\(assertions) bottom=content,viewport,inset trailing=rtl point=id=one_shot user=protected empty=redelivered")
        } else {
            for defect in failed { print("SCROLL_POSITION_EDGE_BASELINE_DEFECT: \(defect)") }
            print("SCROLL_POSITION_EDGE_FAILED failures=\(failed.count)/\(assertions)")
            exit(1)
        }
    }
}
