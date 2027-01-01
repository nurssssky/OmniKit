import SwiftUI
import UIKit

// Model only ScrollAttachment's owner/sample lifecycle: updating the
// configuration retains the sample; detach restores then resets the sample.
// The compiled production modifier supplies all inset and offset policy.
protocol HostAnchorAttachment {
    var freshSample: Any { get }
    @MainActor func observe(_ scroll: UIScrollView, sample: inout Any)
    @MainActor func disconnect(_ scroll: UIScrollView, sample: Any)
}

struct ScrollAttachment<Sample>: View, HostAnchorAttachment {
    let initial: Sample
    var observesChanges = false
    var restore: (@MainActor (UIScrollView, Sample) -> Void)?
    let update: @MainActor (UIScrollView, UIView, inout Sample) -> Void

    var freshSample: Any { initial }
    @MainActor func observe(_ scroll: UIScrollView, sample: inout Any) {
        var typedSample = sample as! Sample
        update(scroll, UIView(), &typedSample)
        sample = typedSample
    }
    @MainActor func disconnect(_ scroll: UIScrollView, sample: Any) {
        restore?(scroll, sample as! Sample)
    }
}

@MainActor
final class HostAnchorOwner {
    private var configuration: HostAnchorAttachment
    private var sample: Any

    private static func attachment<V: View>(_ view: V) -> HostAnchorAttachment {
        guard let background = view as? HostBackground,
              let attachment = background.background as? HostAnchorAttachment else {
            preconditionFailure("Missing actual anchor modifier attachment")
        }
        return attachment
    }

    init<V: View>(_ view: V) {
        configuration = Self.attachment(view)
        sample = configuration.freshSample
    }
    func replace<V: View>(_ view: V) { configuration = Self.attachment(view) }
    func observe(_ scroll: UIScrollView) { configuration.observe(scroll, sample: &sample) }
    func detach(_ scroll: UIScrollView) {
        configuration.disconnect(scroll, sample: sample)
        sample = configuration.freshSample
    }
}

@main
struct DefaultScrollAnchorRoleHostTests {
    @MainActor
    static func main() {
        let content = HostContent()
        var failures: [String] = []
        var assertions = 0
        func check(_ condition: Bool, _ defect: String) {
            assertions += 1
            if !condition { failures.append(defect) }
        }
        func insets(_ scroll: UIScrollView, _ expected: UIEdgeInsets, _ label: String) {
            check(scroll.contentInset == expected,
                  "\(label): expected \(expected), got \(scroll.contentInset)")
        }

        let scroll = UIScrollView()
        scroll.contentSize = CGSize(width: 60, height: 60)
        let base = UIEdgeInsets(top: 10, left: 20, bottom: 0, right: 0)
        scroll.contentInset = base
        let owner = HostAnchorOwner(content.defaultScrollAnchor(.center, for: .alignment))
        owner.observe(scroll)
        insets(scroll, .init(top: 25, left: 30, bottom: 0, right: 0), "initial alignment")

        // The external base changes while the alignment contribution is
        // still installed. A role update must remove only its own share.
        scroll.contentInset.top += 7
        scroll.contentInset.left += 2
        scroll.contentInset.bottom += 3
        scroll.contentInset.right += 4
        let newBase = UIEdgeInsets(top: 17, left: 22, bottom: 3, right: 4)
        scroll.isDragging = true
        let userOffset = CGPoint(x: -15, y: -11)
        scroll.contentOffset = userOffset
        let writesBefore = scroll.offsets.count
        owner.replace(content.defaultScrollAnchor(.center, for: .sizeChanges))
        owner.observe(scroll)
        insets(scroll, newBase, "alignment to sizeChanges")
        check(scroll.offsets.count == writesBefore && scroll.contentOffset == userOffset,
              "sizeChanges role update fought the user's drag")
        owner.observe(scroll)
        insets(scroll, newBase, "repeated sizeChanges")

        scroll.isDragging = false
        owner.replace(content.defaultScrollAnchor(.center, for: .alignment))
        owner.observe(scroll)
        let aligned = UIEdgeInsets(top: 27, left: 29, bottom: 3, right: 4)
        insets(scroll, aligned, "sizeChanges to alignment")
        owner.observe(scroll)
        insets(scroll, aligned, "repeated alignment")

        let writesBeforeInitialRole = scroll.offsets.count
        owner.replace(content.defaultScrollAnchor(.center, for: .initialOffset))
        owner.observe(scroll)
        insets(scroll, newBase, "alignment to initialOffset")
        check(scroll.offsets.count == writesBeforeInitialRole,
              "initialOffset replayed after initial layout")
        owner.detach(scroll)
        insets(scroll, newBase, "detach after alignment ownership removed")

        // A fresh attachment reacquires alignment; nil removes it, and
        // detaching an aligned owner restores the latest external base.
        owner.replace(content.defaultScrollAnchor(.center, for: .alignment))
        owner.observe(scroll)
        insets(scroll, aligned, "reattach alignment")
        owner.replace(content.defaultScrollAnchor(nil, for: .alignment))
        owner.observe(scroll)
        insets(scroll, newBase, "nil anchor")
        owner.replace(content.defaultScrollAnchor(.center, for: .alignment))
        owner.observe(scroll)
        insets(scroll, aligned, "restore anchor")
        scroll.contentInset.top += 5
        scroll.contentInset.bottom += 6
        owner.detach(scroll)
        insets(scroll, .init(top: 22, left: 22, bottom: 9, right: 4), "detach with external changes")

        // In the same sample lifecycle, the all-role configuration also
        // owns alignment; changing to an explicit non-alignment role clears it.
        let allScroll = UIScrollView()
        allScroll.contentSize = CGSize(width: 60, height: 60)
        allScroll.contentInset = base
        // Model independent adjusted inset (e.g. a safe-area contribution).
        allScroll.adjustedContentInset.top += 4
        let allOwner = HostAnchorOwner(content.defaultScrollAnchor(.center))
        allOwner.observe(allScroll)
        insets(allScroll, .init(top: 23, left: 30, bottom: 0, right: 0), "all roles")
        allScroll.isDecelerating = true
        let writesBeforeDeceleration = allScroll.offsets.count
        allOwner.replace(content.defaultScrollAnchor(.center, for: .sizeChanges))
        allOwner.observe(allScroll)
        insets(allScroll, base, "all roles to sizeChanges")
        check(allScroll.adjustedContentInset.top == 14, "safe-area inset not preserved")
        check(allScroll.offsets.count == writesBeforeDeceleration, "deceleration interrupted")
        allOwner.replace(content.defaultScrollAnchor(.center))
        allOwner.observe(allScroll)
        insets(allScroll, .init(top: 23, left: 30, bottom: 0, right: 0), "sizeChanges to all roles")
        allOwner.replace(content.defaultScrollAnchor(.center, for: .initialOffset))
        allOwner.observe(allScroll)
        insets(allScroll, base, "all roles to initialOffset")
        allOwner.detach(allScroll)
        insets(allScroll, base, "all roles detach without double removal")

        // Ordinary scrollable-size behavior is unchanged by the fix.
        let tall = UIScrollView()
        tall.contentSize = CGSize(width: 100, height: 300)
        let initial = HostAnchorOwner(content.defaultScrollAnchor(.center, for: .initialOffset))
        initial.observe(tall)
        check(tall.contentOffset == CGPoint(x: 0, y: 100), "fresh initialOffset")
        tall.contentSize.height = 340
        initial.observe(tall)
        check(tall.contentOffset == CGPoint(x: 0, y: 100), "initialOffset repeated on growth")
        let sizeChanges = HostAnchorOwner(content.defaultScrollAnchor(.center, for: .sizeChanges))
        sizeChanges.observe(tall)
        check(tall.contentOffset == CGPoint(x: 0, y: 100), "sizeChanges applied initialOffset")
        tall.contentSize.height = 380
        sizeChanges.observe(tall)
        check(tall.contentOffset == CGPoint(x: 0, y: 120), "sizeChanges lost resize policy")

        if failures.isEmpty {
            print("DEFAULT_SCROLL_ANCHOR_ROLE_HOST_PASS assertions=\(assertions) roles=cleared+reacquired external=preserved detach=restored user=protected")
        } else {
            for defect in failures { print("DEFAULT_SCROLL_ANCHOR_ROLE_HOST_DEFECT: \(defect)") }
            print("DEFAULT_SCROLL_ANCHOR_ROLE_HOST_FAILED failures=\(failures.count)/\(assertions)")
            exit(1)
        }
    }
}
