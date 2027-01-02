import SwiftUI

// These are arithmetic invariants of the existing snap algorithms only.
// This test makes no statement about native gesture, velocity or layout policy.
@main
struct ScrollTargetNumericsHostTest {
    static func main() {
        var assertions = 0
        var failures = 0
        func check(_ actual: CGFloat, _ expected: CGFloat, _ label: String) {
            assertions += 1
            if actual != expected {
                failures += 1
                print("SCROLL_TARGET_NUMERICS_DEFECT \(label): got \(actual) expected \(expected)")
            }
        }
        let huge = CGFloat.greatestFiniteMagnitude
        func snap<B: ScrollTargetBehavior>(_ behavior: B, proposed: CGFloat, original: CGFloat = 0,
                                            viewport: CGFloat, frames: [CGFloat] = [], axis: Axis) -> CGPoint {
            let frameRects = frames.map { CGRect(x: $0, y: $0, width: 0, height: 0) }
            let originalPoint = axis == .horizontal ? CGPoint(x: original, y: 7) : CGPoint(x: 7, y: original)
            let proposedPoint = axis == .horizontal ? CGPoint(x: proposed, y: 7) : CGPoint(x: 7, y: proposed)
            let axes: Axis.Set = axis == .horizontal ? .horizontal : .vertical
            let context = ScrollTargetBehaviorContext(
                originalTarget: ScrollTarget(rect: CGRect(origin: originalPoint, size: .zero)),
                velocity: .zero, contentSize: .zero, containerSize: CGSize(width: viewport, height: viewport),
                axes: axes, environment: EnvironmentValues(), targets: frameRects)
            var target = ScrollTarget(rect: CGRect(origin: proposedPoint, size: .zero))
            behavior.updateTarget(&target, context: context)
            check(axis == .horizontal ? target.rect.origin.y : target.rect.origin.x, 7, "inactive axis")
            return target.rect.origin
        }
        for axis: Axis in [.horizontal, .vertical] {
            func selected(_ point: CGPoint) -> CGFloat { axis == .horizontal ? point.x : point.y }
            let paging = PagingScrollTargetBehavior()
            func page(_ value: CGFloat, _ size: CGFloat, _ expected: CGFloat, _ label: String) {
                check(selected(snap(paging, proposed: value, viewport: size, axis: axis)), expected, label)
            }
            // The nearest page is less than one representable unit away:
            // dividing these finite numbers directly overflows.
            page(1e250, 1e-250, 1e250, "overflowing positive quotient")
            page(-1e250, 1e-250, -1e250, "overflowing negative quotient")
            page(1, CGFloat.leastNonzeroMagnitude, 1, "tiny positive page")
            page(-1, CGFloat.leastNonzeroMagnitude, -1, "tiny negative page")
            // If the mathematically closest page lies beyond finite CGFloat
            // values, retain the closest finite grid neighbor.
            let largePage = huge * 0.6
            page(huge, largePage, largePage, "unrepresentable next positive page")
            page(-huge, largePage, -largePage, "unrepresentable next negative page")
            // Invalid/nonpositive container dimensions must not poison an
            // otherwise finite target. Unknown native policy is not implied.
            page(123, .infinity, 123, "nonfinite viewport")
            page(123, .nan, 123, "NaN viewport")
            page(123, 0, 123, "zero viewport")
            page(123, -1, 123, "negative viewport")
            // One third of a 320-point layout rounds up in CGFloat. Its
            // exact 1.5-page boundary is slightly beyond 160, although
            // dividing 160 by the stored page size rounds to exactly 1.5.
            // Compare distances to the two grid origins (not the quotient).
            let third = CGFloat(320) / 3
            page(160, third, third, "fractional viewport just before midpoint")
            page(-160, third, -third, "negative fractional viewport before midpoint")
            page(CGFloat(160).nextUp, third, 2 * third, "fractional viewport past midpoint")
            page((-CGFloat(160)).nextDown, third, -2 * third, "negative fractional viewport past midpoint")
            // Keep the existing away-from-zero tie policy.
            for (input, expected): (CGFloat, CGFloat) in [(49, 0), (50, 100), (149, 100), (150, 200),
                                                           (-49, 0), (-50, -100), (-149, -100), (-150, -200)] {
                page(input, 100, expected, "ordinary page rounding")
            }

            func view(_ value: CGFloat, _ frames: [CGFloat], _ expected: CGFloat,
                      _ label: String, original: CGFloat = 0, limited: Bool = false) {
                let policy: ViewAlignedScrollTargetBehavior.LimitBehavior = limited ? .alwaysByOne : .never
                let behavior = ViewAlignedScrollTargetBehavior(limitBehavior: policy)
                check(selected(snap(behavior, proposed: value, original: original,
                                    viewport: 1, frames: frames, axis: axis)), expected, label)
            }
            // When all positions precede a far-away proposal, nearest is
            // the maximum, even if all subtracted distances round the same
            // or overflow. Analogous cases check the lower endpoint.
            view(huge, [-huge, -huge / 2], -huge / 2, "overflowing distances")
            view(1e20, [1, 2, 3], 3, "rounded-away position distinction")
            view(-1e20, [-1, -2, -3], -3, "lower endpoint")
            view(-huge, [huge, huge / 2], huge / 2, "positive positions")
            view(1, [-1e20, 1e20], 1e20, "rounded-away bracket distinction")
            view(-1, [-1e20, 1e20], -1e20, "negative bracket distinction")
            view(0, [-huge, huge], -huge, "wide midpoint tie")
            // Existing tie/order, deduplication and limit constraints.
            view(5, [10, 0, 0, 10], 0, "ordinary midpoint tie")
            view(6, [10, 0, 20], 10, "ordinary bracket")
            view(1e20, [1, 2, 3, 4], 2, "limited forward", original: 1, limited: true)
            view(1, [1, 2, 3, 4], 3, "limited reverse", original: 1e20, limited: true)

            // At ordinary scales, the original nearest-distance policy is
            // well-conditioned. Compare with its linear oracle, including
            // repeated and unsorted positions and exact half-step ties.
            let normalFrames: [CGFloat] = [23, -10, 4, 1, 4, 15, -3]
            let normalPositions = Set(normalFrames).sorted()
            for step in -40...60 {
                let proposed = CGFloat(step) / 2
                let expected = normalPositions.min {
                    abs($0 - proposed) < abs($1 - proposed)
                }!
                view(proposed, normalFrames, expected, "linear nearest oracle")
            }
        }
        print("SCROLL_TARGET_NUMERICS_RESULT assertions=\(assertions) failures=\(failures)")
        if failures > 0 { exit(1) }
        print("SCROLL_TARGET_NUMERICS_HOST_PASS assertions=\(assertions)")
    }
}
