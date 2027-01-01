import Foundation

@main
struct ScrollTransitionCurveHostTests {
    static func main() {
        typealias Configuration = ScrollTransitionConfiguration
        func weight(_ configuration: Configuration, _ distance: Double,
                    item: Double = 80, viewport: Double = 100) -> Double {
            edgeWeight(configuration, distance: distance, item: item, viewport: viewport)
        }
        func check(_ actual: Double, _ expected: Double, _ label: String) {
            guard actual.isFinite, abs(actual - expected) < 1e-6 else {
                print("SCROLL_TRANSITION_CURVE_FAIL \(label): got \(actual), expected \(expected)")
                exit(1)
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
        print("SCROLL_TRANSITION_CURVE_HOST_PASS easeIn=0.684643 easeOut=0.315357 forward=custom boundaries=unchanged linear=unchanged")
    }
}
