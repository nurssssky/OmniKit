import Foundation
import SwiftUI

// Real public provider View modifier, fake owned local target geometry and
// attachment lifecycle, real main Dispatch queue. Same test for both sources.
@main
struct ScrollVisibilityReattachProbe {
    static func drain() -> Bool {
        var completed = false
        DispatchQueue.main.async { completed = true }
        let deadline = Date().addingTimeInterval(2)
        while !completed && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        }
        return completed
    }

    static func main() {
        let on = CGRect(x: 0, y: 0, width: 100, height: 100)
        let off = CGRect(x: 0, y: 101, width: 100, height: 100)
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append(label) }
        }
        func fixture(_ action: @escaping (Bool) -> Void) -> HostOwner {
            let modified = HostContent().onScrollVisibilityChange(threshold: 0.5, action)
            guard let background = modified as? HostBackground,
                  let attachment = background.background as? HostAttachment else {
                preconditionFailure("Owned host shape not installed")
            }
            return attachment.owner()
        }

        // A visibility threshold compares the fraction of a view area, not
        // the size of the coordinates themselves. Test scale invariance at
        // finite sizes whose area products overflow/underflow Double.
        for scale: CGFloat in [1, 1e200, 1e-200] {
            let full = CGRect(x: 0, y: 0, width: scale, height: scale)
            let half = CGRect(x: 0, y: 0, width: scale / 2, height: scale)
            let quarter = CGRect(x: 0, y: 0, width: scale / 2, height: scale / 2)
            let touches = CGRect(x: scale, y: 0, width: scale, height: scale)
            check(full.isVisible(in: full, threshold: 1), "full visible scale \(scale)")
            check(full.isVisible(in: half, threshold: 0.5), "half visible scale \(scale)")
            check(!full.isVisible(in: half, threshold: 0.5.nextUp), "half below next threshold scale \(scale)")
            check(full.isVisible(in: quarter, threshold: 0.25), "quarter visible scale \(scale)")
            check(!full.isVisible(in: quarter, threshold: 0.25.nextUp), "quarter below next threshold scale \(scale)")
            check(!full.isVisible(in: touches, threshold: 0), "touch excluded scale \(scale)")
        }

        var sameVisible: [Bool] = []
        let a = fixture { sameVisible.append($0) }
        a.observe(on)
        a.rematch(on)
        check(drain(), "main queue drain timed out")
        check(sameVisible == [true], "visible replacement emitted stale/duplicate events: \(sameVisible)")

        var nowInvisible: [Bool] = []
        let b = fixture { nowInvisible.append($0) }
        b.observe(on)
        b.rematch(off)
        check(drain(), "main queue drain timed out")
        check(nowInvisible == [true, false], "invisible replacement emitted duplicate detach: \(nowInvisible)")

        var trueDetach: [Bool] = []
        let c = fixture { trueDetach.append($0) }
        c.observe(on)
        c.observe(on)
        c.detach()
        c.detach()
        check(trueDetach == [true], "detach was not asynchronous")
        check(drain(), "main queue drain timed out")
        check(trueDetach == [true, false], "true detach lost/duplicated callback: \(trueDetach)")
        c.observe(on)
        c.observe(on)
        check(trueDetach == [true, false, true], "later reattach did not deliver a fresh observation: \(trueDetach)")

        var initiallyInvisible: [Bool] = []
        let d = fixture { initiallyInvisible.append($0) }
        d.observe(off)
        d.observe(off)
        d.detach()
        check(drain(), "main queue drain timed out")
        check(initiallyInvisible == [false], "invisible detach unexpectedly delivered: \(initiallyInvisible)")
        d.observe(off)
        d.observe(on)
        d.observe(on)
        check(initiallyInvisible == [false, false, true], "initial/crossing delivery changed: \(initiallyInvisible)")

        if failures.isEmpty {
            print("SCROLL_VISIBILITY_REAL_QUEUE_PASS visible_rematch=dedup invisible_rematch=once detach=async reappear=fresh")
        } else {
            for failure in failures { print("SCROLL_VISIBILITY_BASELINE_DEFECT: \(failure)") }
            exit(1)
        }
    }
}
