import Foundation
import SwiftUI

private struct ProbeVector: VectorArithmetic {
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

private struct ProbePoint: Animatable {
    var data: ProbeVector
    var animatableData: ProbeVector {
        get { data }
        set { data = newValue }
    }
}

@main
struct KeyframeSpringContinuityTest {
    static func main() {
        var failures: [String] = []
        func check(_ actual: Double, _ expected: Double, _ title: String, tolerance: Double = 1e-8) {
            if !actual.isFinite || abs(actual - expected) > tolerance {
                failures.append("\(title): actual=\(actual), expected=\(expected)")
            }
        }

        let first = Spring(response: 1, dampingRatio: 1)
        let second = Spring(response: 0.6, dampingRatio: 0.4)
        let start = 1.0, destination = 10.0, initialVelocity = 0.5
        let cut = 0.07, epsilon = 1e-6
        let endpoint = start + first.value(target: destination - start,
                                           initialVelocity: initialVelocity, time: cut)
        let velocity = first.velocity(target: destination - start,
                                     initialVelocity: initialVelocity, time: cut)
        precondition(abs(endpoint - destination) > 5, "intentionally truncate an in-flight spring")

        let cubic = KeyframeTimeline(initialValue: start) {
            SpringKeyframe(destination, duration: cut, spring: first, startVelocity: initialVelocity)
            CubicKeyframe(17.0, duration: 1)
        }
        check(cubic.duration, cut + 1, "spring-cubic total duration")
        check(cubic.value(time: cut), endpoint, "spring-cubic join position")
        check((cubic.value(time: cut) - cubic.value(time: cut - epsilon)) / epsilon,
              velocity, "spring-cubic left velocity", tolerance: 1e-3)
        check((cubic.value(time: cut + epsilon) - cubic.value(time: cut)) / epsilon,
              velocity, "spring-cubic right velocity", tolerance: 1e-3)
        check(cubic.value(time: cubic.duration), 17, "terminal cubic reaches target")

        let spring = KeyframeTimeline(initialValue: start) {
            SpringKeyframe(destination, duration: cut, spring: first, startVelocity: initialVelocity)
            SpringKeyframe(-5.0, duration: 0.4, spring: second)
        }
        check(spring.value(time: cut), endpoint, "spring-spring join position")
        for dt in [0.001, 0.025, 0.1, 0.3] {
            let expected = endpoint + second.value(target: -5 - endpoint, initialVelocity: velocity, time: dt)
            check(spring.value(time: cut + dt), expected, "retargeted spring dt=\(dt)")
        }
        check((spring.value(time: cut + epsilon) - spring.value(time: cut)) / epsilon,
              velocity, "spring-spring right velocity", tolerance: 1e-3)
        // Preserve the established terminal endpoint convention: no new
        // claim about the native framework's short terminal-spring policy.
        check(spring.value(time: spring.duration), -5, "terminal spring still reaches target")
        check(spring.value(time: 10), -5, "terminal spring clamped")

        let move = KeyframeTimeline(initialValue: start) {
            SpringKeyframe(destination, duration: cut, spring: first, startVelocity: initialVelocity)
            MoveKeyframe(42.0)
            LinearKeyframe(43.0, duration: 1)
        }
        check(move.value(time: cut - epsilon),
              start + first.value(target: destination - start, initialVelocity: initialVelocity, time: cut - epsilon),
              "pre-Move physical spring")
        check(move.value(time: cut), 42, "explicit MoveKeyframe still jumps")
        check(move.value(time: cut + 0.5), 42.5, "linear from explicit move")
        let zero = KeyframeTimeline(initialValue: start) {
            SpringKeyframe(destination, duration: 0, spring: first)
            LinearKeyframe(15.0, duration: 1)
        }
        check(zero.value(time: 0), destination, "zero-duration spring keeps instant target")

        let vStart = ProbePoint(data: ProbeVector(x: 2, y: -3))
        let vTarget = ProbePoint(data: ProbeVector(x: 12, y: 5))
        let vSpeed = ProbePoint(data: ProbeVector(x: -1, y: 2))
        let vFinal = ProbePoint(data: ProbeVector(x: 4, y: 8))
        let vector = KeyframeTimeline(initialValue: vStart) {
            SpringKeyframe(vTarget, duration: cut, spring: first, startVelocity: vSpeed)
            CubicKeyframe(vFinal, duration: 0.5)
        }
        let vEndpoint = vStart.data + first.value(target: vTarget.data - vStart.data,
                                                 initialVelocity: vSpeed.data, time: cut)
        let vVelocity = first.velocity(target: vTarget.data - vStart.data,
                                       initialVelocity: vSpeed.data, time: cut)
        let joined = vector.value(time: cut).data
        check(joined.x, vEndpoint.x, "vector x join")
        check(joined.y, vEndpoint.y, "vector y join")
        var observed = vector.value(time: cut + epsilon).data - joined
        observed.scale(by: 1 / epsilon)
        check(observed.x, vVelocity.x, "vector x velocity", tolerance: 1e-3)
        check(observed.y, vVelocity.y, "vector y velocity", tolerance: 1e-3)

        if failures.isEmpty {
            print("KEYFRAME_SPRING_CONTINUITY_PASS cubic=C1 retarget=C1 vector=C1 terminal=target move=jump zero=instant")
        } else {
            for failure in failures { print(failure) }
            print("KEYFRAME_SPRING_CONTINUITY_FAIL count=\(failures.count)")
            exit(1)
        }
    }
}
