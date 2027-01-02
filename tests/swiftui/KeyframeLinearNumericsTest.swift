import Foundation
import SwiftUI

private struct PairVector: VectorArithmetic {
    var x: Double
    var y: Double
    static var zero: Self { .init(x: 0, y: 0) }
    static func + (lhs: Self, rhs: Self) -> Self {
        .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }
    static func - (lhs: Self, rhs: Self) -> Self {
        .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }
    mutating func scale(by rhs: Double) { x *= rhs; y *= rhs }
    var magnitudeSquared: Double { x * x + y * y }
}

private struct PairPoint: Animatable {
    var animatableData: PairVector
}

@main
struct KeyframeLinearNumericsTest {
    static func main() {
        var count = 0
        var failures: [String] = []
        func check(_ actual: Double, _ expected: Double, _ label: String) {
            count += 1
            let tolerance = 8 * max(expected.ulp, Double.leastNonzeroMagnitude)
            if !actual.isFinite || abs(actual - expected) > tolerance {
                failures.append("\(label): actual=\(actual), expected=\(expected)")
            }
        }

        // Real source KeyframeTimeline's convex interpolation and the
        // physical derivative can be finite even when target-from cannot.
        let magnitude = 1e308
        let scalar = KeyframeTimeline(initialValue: -magnitude) {
            LinearKeyframe(magnitude, duration: 4)
            CubicKeyframe(magnitude, duration: 1)
        }
        let reverse = KeyframeTimeline(initialValue: magnitude) {
            LinearKeyframe(-magnitude, duration: 4)
            CubicKeyframe(-magnitude, duration: 1)
        }
        for (t, value) in [(0.0, -magnitude), (1, -0.5 * magnitude),
                           (2, 0), (3, 0.5 * magnitude), (4, magnitude)] {
            check(scalar.value(time: t), value, "opposite scalar t=\(t)")
            check(reverse.value(time: t), -value, "reversed scalar t=\(t)")
        }
        // The cubic segment inherits the representable linear velocity
        // (+/- 5e307 per second) and ends with a zero tangent.
        let joinExpected = magnitude + 0.125 * (0.5 * magnitude)
        check(scalar.value(time: 4.5), joinExpected, "linear derivative at cubic join")
        check(reverse.value(time: 4.5), -joinExpected, "reversed derivative at cubic join")
        check(scalar.value(time: 5), magnitude, "terminal target")

        // The previous cubic's automatic outgoing tangent must use the
        // following linear leg's representable derivative, too.
        let preceding = KeyframeTimeline(initialValue: -0.9 * magnitude) {
            CubicKeyframe(-magnitude, duration: 1, startVelocity: 0)
            LinearKeyframe(magnitude, duration: 4)
        }
        let midpoint = -0.9 * magnitude + 0.5 * (-magnitude + 0.9 * magnitude)
            - 0.125 * (0.5 * magnitude)
        check(preceding.value(time: 0.5), midpoint, "cubic tangent from next linear segment")
        check(preceding.value(time: 1), -magnitude, "cubic to linear boundary")

        let eased = KeyframeTimeline(initialValue: -magnitude) {
            LinearKeyframe(magnitude, duration: 4, timingCurve: .easeInOut)
            CubicKeyframe(magnitude, duration: 1)
        }
        check(eased.value(time: 0), -magnitude, "eased start")
        check(eased.value(time: 2), 0, "eased midpoint")
        check(eased.value(time: 4), magnitude, "zero eased terminal tangent")
        check(eased.value(time: 4.5), magnitude, "cubic after zero slope")

        let vector = KeyframeTimeline(initialValue: PairPoint(animatableData: .init(x: magnitude, y: 3))) {
            LinearKeyframe(PairPoint(animatableData: .init(x: -magnitude, y: 11)), duration: 4)
        }
        for (t, x) in [(0.0, magnitude), (1, 0.5 * magnitude),
                       (2, 0), (3, -0.5 * magnitude), (4, -magnitude)] {
            let value = vector.value(time: t).animatableData
            check(value.x, x, "opposite vector x t=\(t)")
            check(value.y, 3 + 2 * t, "independent vector y t=\(t)")
        }

        // A finite delta does not make subtraction from the far endpoint
        // well conditioned near the other endpoint.
        let large = 1e100
        let fraction = 1 - 0x1p-52
        let small = KeyframeTimeline(initialValue: large) {
            LinearKeyframe(1.0, duration: 1)
        }
        check(small.value(progress: fraction), large * (1 - fraction) + fraction,
              "near-terminal interpolation avoids cancellation")

        let equal = KeyframeTimeline(initialValue: magnitude) {
            LinearKeyframe(magnitude, duration: 1)
        }
        for p in [0.0, 0.125, 0.3, 0.5, 0.75, fraction, 1] {
            check(equal.value(progress: p), magnitude, "stationary large p=\(p)")
        }

        if failures.isEmpty {
            print("KEYFRAME_LINEAR_NUMERICS_PASS cases=\(count)")
        } else {
            for failure in failures { print(failure) }
            print("KEYFRAME_LINEAR_NUMERICS_FAIL count=\(failures.count)/\(count)")
            exit(1)
        }
    }
}
