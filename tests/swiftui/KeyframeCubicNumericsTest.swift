import SwiftUI

private struct CubicVector: VectorArithmetic {
    var x: Double
    var y: Double
    static var zero: Self { .init(x: 0, y: 0) }
    static func + (lhs: Self, rhs: Self) -> Self { .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: Self, rhs: Self) -> Self { .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    mutating func scale(by rhs: Double) { x *= rhs; y *= rhs }
    var magnitudeSquared: Double { x * x + y * y }
}

private struct CubicPoint: Animatable {
    var animatableData: CubicVector
}

@main
struct KeyframeCubicNumericsTest {
    static func main() {
        var count = 0
        var failures: [String] = []
        func check(_ actual: Double, _ expected: Double, _ label: String, tolerance: Double = 8) {
            count += 1
            if !actual.isFinite || abs(actual - expected) > tolerance * max(expected.ulp, Double.leastNonzeroMagnitude) {
                failures.append("\(label): actual=\(actual), expected=\(expected)")
            }
        }
        let m = 1e308
        // Zero-tangent cubic Hermite values are convex combinations.
        // The independently known binary-exact coefficients below do not
        // form target-from, which overflows at this scale.
        for sign: Double in [1, -1] {
            let from = -sign * m
            let to = sign * m
            let timeline = KeyframeTimeline(initialValue: from) {
                CubicKeyframe(to, duration: 4, startVelocity: 0, endVelocity: 0)
            }
            for (p, fraction) in [(0.0, -1.0), (0.25, -0.6875), (0.5, 0), (0.75, 0.6875), (1, 1)] {
                check(timeline.value(progress: p), sign * fraction * m, "convex extrema \(sign) \(p)")
            }
            // Isolate the inherited physical derivative as the starting
            // velocity of a zero-displacement cubic. Its midpoint equals
            // one eighth of that velocity.
            for (time, derivative) in [(0.0, 0.0), (1, 0.5625 * m), (2, 0.75 * m), (3, 0.5625 * m)] {
                let fresh = KeyframeTimeline(initialValue: 0.0,
                                             inheritedVelocity: timeline.velocitySnapshot(time: time)) {
                    CubicKeyframe(0, duration: 1, endVelocity: 0)
                }
                check(fresh.value(time: 0.5), sign * derivative / 8, "inherited analytic derivative \(time)")
            }
        }
        let t = 1 - 0x1p-40
        let u = 1 - t
        let small = KeyframeTimeline(initialValue: 1e100) {
            CubicKeyframe(1, duration: 1, startVelocity: 0, endVelocity: 0)
        }
        let smallExpected = 1e100 * (u * u * (1 + 2 * t)) + 1
        check(small.value(progress: t), smallExpected, "near-end complement")
        check(small.value(progress: 1), 1, "exact terminal value")

        let vector = KeyframeTimeline(initialValue: CubicPoint(animatableData: .init(x: -m, y: 2))) {
            CubicKeyframe(CubicPoint(animatableData: .init(x: m, y: 18)), duration: 4)
        }
        for (p, x, y) in [(0.0, -m, 2.0), (0.25, -0.6875 * m, 4.5), (0.5, 0, 10),
                          (0.75, 0.6875 * m, 15.5), (1, m, 18)] {
            let result = vector.value(progress: p).animatableData
            check(result.x, x, "vector extreme component \(p)")
            check(result.y, y, "vector independent component \(p)")
        }
        // The central difference is m/2, although the full endpoint
        // difference overflows. Binary Hermite coefficients known at .5.
        let joined = KeyframeTimeline(initialValue: -m) {
            CubicKeyframe(0, duration: 2, startVelocity: 0)
            CubicKeyframe(m, duration: 2, endVelocity: 0)
        }
        check(joined.value(time: 1), -0.625 * m, "central tangent incoming")
        check(joined.value(time: 2), 0, "central tangent join")
        check(joined.value(time: 3), 0.625 * m, "central tangent outgoing")
        check(joined.value(time: 4), m, "central tangent final")

        for duration: Double in [8, 16] {
            let cancelling = KeyframeTimeline(initialValue: m) {
                CubicKeyframe(m, duration: duration, startVelocity: m, endVelocity: m)
            }
            check(cancelling.value(time: duration / 2), m, "cancelling position tangents")
        }
        let base = 1.7e308
        let derivative = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(base / 1.5, duration: 1, startVelocity: -m, endVelocity: m)
        }
        let fresh = KeyframeTimeline(initialValue: 0.0,
                                     inheritedVelocity: derivative.velocitySnapshot(time: 0.5)) {
            CubicKeyframe(0.0, duration: 1, endVelocity: 0)
        }
        check(fresh.value(time: 0.5), base / 8, "cancelling analytic derivative tangents")

        // A very small duration need not imply an infinite physical
        // derivative when the displacement is comparably small.
        let d = 0x1p-1070
        let short = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(d, duration: d, startVelocity: 0, endVelocity: 0)
        }
        let inherited = KeyframeTimeline(initialValue: 0.0,
                                         inheritedVelocity: short.velocitySnapshot(time: d / 2)) {
            CubicKeyframe(0.0, duration: 1, endVelocity: 0)
        }
        check(inherited.value(time: 0.5), 1.5 / 8, "overflowing derivative quotient")
        let explicit = KeyframeTimeline(initialValue: -m) {
            CubicKeyframe(m, duration: 4, startVelocity: m, endVelocity: -m)
        }
        let explicitStart = KeyframeTimeline(initialValue: 0.0,
                                            inheritedVelocity: explicit.velocitySnapshot(time: 0)) {
            CubicKeyframe(0, duration: 1, endVelocity: 0)
        }
        check(explicit.value(time: 0), -m, "exact explicit starting position")
        check(explicitStart.value(time: 0.5), m / 8, "exact explicit starting tangent")
        let unrepresentableTangent = KeyframeTimeline(initialValue: -m) {
            CubicKeyframe(-m, duration: 8, startVelocity: m, endVelocity: -m)
        }
        check(unrepresentableTangent.value(time: 4), m, "large tangent plus opposite position")
        let unrepresentableDerivative = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe((4.0 / 3.0) * m, duration: 1, startVelocity: m, endVelocity: m)
        }
        let restarted = KeyframeTimeline(initialValue: 0.0,
                                         inheritedVelocity: unrepresentableDerivative.velocitySnapshot(time: 0.5)) {
            CubicKeyframe(0, duration: 1, endVelocity: 0)
        }
        check(restarted.value(time: 0.5), 1.5 * m / 8, "large derivative plus opposing tangents")

        let long = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(m, duration: m, startVelocity: 0, endVelocity: 0)
        }
        let elapsed = 1e268
        let tinyT = elapsed / m
        let smallDerivative = KeyframeTimeline(initialValue: 0.0,
                                               inheritedVelocity: long.velocitySnapshot(time: elapsed)) {
            CubicKeyframe(0, duration: 1, endVelocity: 0)
        }
        check(smallDerivative.value(time: 0.5), 6 * tinyT * (1 - tinyT) / 8,
              "underflowing derivative quotient")
        let largeJoin = KeyframeTimeline(initialValue: -m) {
            CubicKeyframe(0, duration: m, startVelocity: 0)
            CubicKeyframe(m, duration: m, endVelocity: 0)
        }
        check(largeJoin.value(time: m * 0.5), -0.625 * m, "overflowing duration sum in central difference")

        if failures.isEmpty {
            print("KEYFRAME_CUBIC_NUMERICS_PASS cases=\(count)")
        } else {
            for failure in failures { print(failure) }
            print("KEYFRAME_CUBIC_NUMERICS_FAIL count=\(failures.count)/\(count)")
            exit(1)
        }
    }
}
