import Foundation

@main
struct ScrollTransitionCurveHostTests {
    static func main() {
        typealias Configuration = ScrollTransitionConfiguration
        func weight(_ configuration: Configuration, _ distance: Double,
                    item: Double = 80, viewport: Double = 100) -> Double {
            edgeWeight(configuration, distance: distance, item: item, viewport: viewport)
        }
        var assertions = 0, failures = 0
        func check(_ actual: Double, _ expected: Double, _ label: String) {
            assertions += 1
            guard actual.isFinite, abs(actual - expected) < 1e-6 else {
                failures += 1
                print("SCROLL_TRANSITION_CURVE_FAIL \(label): got \(actual), expected \(expected)")
                return
            }
        }
        let easeIn = Configuration.interactive(timingCurve: .easeIn)
        let easeOut = Configuration.interactive(timingCurve: .easeOut)
        let linear = Configuration.interactive(timingCurve: .linear)
        let symmetric = Configuration.interactive(timingCurve: .easeInOut)
        // Known cubic Bezier values halfway from hidden to fully visible.
        // Ease-in retains more edge effect than linear; ease-out retains less.
        check(weight(easeIn, 40), 0.6846431874, "easeIn at half-visible")
        check(weight(easeOut, 40), 0.3153568126, "easeOut at half-visible")
        check(weight(linear, 40), 0.5, "linear midpoint")
        check(weight(symmetric, 40), 0.5, "symmetric midpoint")
        let custom = UnitCurve.bezier(startControlPoint: .init(x: 0.1, y: 0.6),
                                      endControlPoint: .init(x: 0.8, y: 0.9))
        let customConfiguration = Configuration.interactive(timingCurve: custom)
        for (curve, configuration) in [(UnitCurve.easeIn, easeIn), (.easeOut, easeOut),
                                       (.linear, linear), (.easeInOut, symmetric),
                                       (custom, customConfiguration)] {
            check(weight(configuration, -20), 1, "outside viewport")
            check(weight(configuration, 0), 1, "hidden boundary")
            for i in 1..<8 {
                let progress = Double(i) / 8
                check(weight(configuration, progress * 80), 1 - curve.value(at: progress), "forward curve at \(progress)")
            }
            check(weight(configuration, 80), 0, "visible threshold")
            check(weight(configuration, 90), 0, "past threshold")
            check(weight(configuration.threshold(.hidden), -1), 1, "hidden threshold outside")
            check(weight(configuration.threshold(.hidden), 1), 0, "hidden threshold inside")
            check(weight(configuration.threshold(.centered), 45), 1 - curve.value(at: 0.5), "centered threshold")
            check(weight(configuration.threshold(.visible(0.5).inset(by: 10)), 25),
                  1 - curve.value(at: 0.5), "inset threshold")
        }
        // Configuration mode and boundary behavior are unchanged.
        check(weight(.identity, 0), 0, "identity mode")
        check(weight(.animated, 40), 1, "animated before threshold")
        check(weight(.animated, 80), 0, "animated threshold")

        // Interpolation's exact endpoint must be the threshold being
        // approached, even when intermediate arithmetic loses its inset.
        // Test the threshold in an ordinary 80-point item/100-point viewport.
        let far = Configuration.Threshold.hidden.inset(by: 1e16)
        let near = Configuration.Threshold.hidden.inset(by: 1)
        check(weight(linear.threshold(far.interpolated(towards: near, amount: 0.0)), 45),
              weight(linear.threshold(far), 45), "large inset, exact source")
        check(weight(linear.threshold(far.interpolated(towards: near, amount: 1.0)), 0.5),
              0.5, "large inset, exact destination")
        check(weight(linear.threshold(near.interpolated(towards: far, amount: 0.0)), 0.5),
              0.5, "small inset, exact source")
        check(weight(linear.threshold(far.interpolated(towards: near, amount: 2.0)), 0.5),
              0.5, "clamped destination")

        // Opposite finite insets can have an unrepresentably large
        // difference, even though their convex combination is finite.
        let positive = Configuration.Threshold.visible(0.5).inset(by: 1e308)
        let negative = Configuration.Threshold.visible(0.5).inset(by: -1e308)
        for (from, to) in [(positive, negative), (negative, positive)] {
            check(weight(linear.threshold(from.interpolated(towards: to, amount: 0.5)), 20),
                  0.5, "opposite finite insets midpoint")
            check(weight(linear.threshold(from.interpolated(towards: to, amount: 0.0)), 20),
                  weight(linear.threshold(from), 20), "opposite finite insets source")
            check(weight(linear.threshold(from.interpolated(towards: to, amount: 1.0)), 20),
                  weight(linear.threshold(to), 20), "opposite finite insets destination")
        }

        // Existing ordinary threshold interpolation must retain its meaning
        // after changing the implementation of the arithmetic.
        let ordinary = Configuration.Threshold.hidden.interpolated(towards: .centered, amount: 0.5)
        check(weight(linear.threshold(ordinary), 22.5), 0.5, "ordinary centered interpolation")
        check(weight(linear.threshold(ordinary), 30, item: 120, viewport: 120), 0.5,
              "interpolation adapts to viewport and item resize")

        // The existing cap is the midpoint of the item and viewport
        // lengths. An overflowing pre-division sum must not erase the cap.
        check(weight(linear, 6e307, item: 1.6e308, viewport: 8e307), 0.5,
              "halfway to finite midpoint after size-sum overflow")
        check(weight(linear, 1.2e308, item: 1.6e308, viewport: 8e307), 0,
              "finite midpoint cap after size-sum overflow")
        check(weight(linear, 1.4e308, item: 1.6e308, viewport: 8e307), 0,
              "past finite midpoint cap after size-sum overflow")
        // A finite positive inset can make the unclamped distance overflow
        // too. The midpoint still has to cap both transition modes.
        for (item, viewport) in [(1.6e308, 8e307), (8e307, 1.6e308), (1.6e308, 1.6e308)] {
            let midpoint = item / 2 + viewport / 2
            let threshold = Configuration.Threshold.centered.inset(by: 1.6e308)
            check(weight(linear.threshold(threshold), midpoint / 2, item: item, viewport: viewport),
                  0.5, "inset midpoint halfway")
            check(weight(linear.threshold(threshold), midpoint, item: item, viewport: viewport),
                  0, "inset midpoint boundary")
            check(weight(Configuration.animated.threshold(threshold), midpoint,
                         item: item, viewport: viewport), 0, "animated inset midpoint boundary")
        }
        // Preserve the sum-then-halve behavior where it is representable;
        // dividing both subnormal operands first rounds one of them to zero.
        let tiny = Double.leastNonzeroMagnitude
        check(weight(linear, tiny, item: 2 * tiny, viewport: tiny), 0.5, "subnormal midpoint")
        check(weight(linear, 2 * tiny, item: 2 * tiny, viewport: tiny), 0, "subnormal midpoint boundary")

        guard failures == 0 else {
            print("SCROLL_TRANSITION_CURVE_HOST_FAIL failures=\(failures)/\(assertions)")
            exit(1)
        }
        print("SCROLL_TRANSITION_CURVE_HOST_PASS easeIn=0.684643 easeOut=0.315357 forward=custom boundaries=unchanged linear=unchanged interpolation=endpoints+finite assertions=\(assertions)")
    }
}
