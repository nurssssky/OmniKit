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
        var checks = 0
        func check(_ condition: Bool, _ label: String) {
            checks += 1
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

        // Preserve the same area fraction after an exactly representable
        // translation. Forming absolute rectangle maxX/maxY first can round
        // a real overlap to zero when its length is smaller than the ULP of
        // the origin, even though origin and size remain valid finite values.
        for anchor: CGFloat in [0x1p30, 0x1p52, 0x1p66] {
            let unit = anchor.nextUp - anchor
            for origin in [anchor, -anchor, 0] {
                let frame = CGRect(x: origin, y: origin, width: 1.25 * unit, height: 1.25 * unit)
                let horizontal = CGRect(x: origin + unit, y: origin, width: unit, height: 1.25 * unit)
                let diagonal = CGRect(x: origin + unit, y: origin + unit, width: unit, height: unit)
                check(frame.isVisible(in: horizontal, threshold: 0.2),
                      "translated horizontal 20% overlap, origin \(origin), unit \(unit)")
                check(!frame.isVisible(in: horizontal, threshold: 0.21), "translated horizontal upper bound")
                check(horizontal.isVisible(in: frame, threshold: 0.25), "translated reversed origins")
                check(!horizontal.isVisible(in: frame, threshold: 0.26), "translated reversed upper bound")
                check(frame.isVisible(in: diagonal, threshold: 0.039), "translated 4% diagonal overlap")
                check(!frame.isVisible(in: diagonal, threshold: 0.041), "translated diagonal upper bound")
            }
        }
        let huge = CGFloat.greatestFiniteMagnitude
        let outer = CGRect(x: huge / 2, y: 0, width: huge, height: 1)
        let other = CGRect(x: huge, y: 0, width: huge, height: 1)
        check(outer.isVisible(in: other, threshold: 0.5), "finite half overlap with overflowing absolute ends")
        check(!outer.isVisible(in: other, threshold: 0.5.nextUp), "finite overlap upper bound with overflowing ends")
        let far = CGRect(x: -huge, y: 0, width: huge, height: 1)
        check(!far.isVisible(in: other, threshold: 0), "overflowing displacement is disjoint")
        let tiny = CGRect(x: 0, y: 0, width: 1e-308, height: 1)
        let vast = CGRect(x: 0, y: 0, width: 1e308, height: 1)
        check(vast.isVisible(in: tiny, threshold: 0), "positive overlap whose fraction underflows is not empty")
        check(!vast.isVisible(in: tiny, threshold: .leastNonzeroMagnitude), "underflowed fraction below positive threshold")
        check(!on.isVisible(in: .null, threshold: 0) && on.isVisible(in: .infinite, threshold: 1),
              "special rectangle intersection behavior")

        // Ordinary signed origins and positive integer extents compare to
        // an independent integer overlap oracle, without large-coordinate
        // cancellation or floating-point threshold ambiguity.
        for x in [-10, 0, 10] {
            for y in [-10, 0, 10] {
                for width in [1, 4, 8] {
                    for height in [1, 4, 8] {
                        let frame = CGRect(x: x, y: y, width: width, height: height)
                        for dx in [-9, -4, 0, 4, 9] {
                            for dy in [-9, -4, 0, 4, 9] {
                                let otherX = x + dx, otherY = y + dy
                                let viewport = CGRect(x: otherX, y: otherY, width: 4, height: 4)
                                let w = max(0, min(x + width, otherX + 4) - max(x, otherX))
                                let h = max(0, min(y + height, otherY + 4) - max(y, otherY))
                                for threshold in [0.0, 0.25, 0.5, 0.75, 1] {
                                    let expected = w > 0 && h > 0 && Double(w * h) / Double(width * height) >= threshold
                                    check(frame.isVisible(in: viewport, threshold: threshold) == expected,
                                          "ordinary integer overlap x=\(x) y=\(y) w=\(width) h=\(height) dx=\(dx) dy=\(dy) t=\(threshold)")
                                }
                            }
                        }
                    }
                }
            }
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
            print("SCROLL_VISIBILITY_REAL_QUEUE_PASS visible_rematch=dedup invisible_rematch=once detach=async reappear=fresh checks=\(checks)")
        } else {
            for failure in failures { print("SCROLL_VISIBILITY_BASELINE_DEFECT: \(failure)") }
            print("SCROLL_VISIBILITY_FAILED failures=\(failures.count)/\(checks)")
            exit(1)
        }
    }
}
