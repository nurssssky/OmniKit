import Foundation
import SwiftUI

private struct MotionRoot {
    var width: Double = 2
    var height: Double = 7
    var untouched = "constant"
}

private struct MotionVector: VectorArithmetic {
    var x: Double
    var y: Double
    static var zero: Self { .init(x: 0, y: 0) }
    static func + (lhs: Self, rhs: Self) -> Self { .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: Self, rhs: Self) -> Self { .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    mutating func scale(by rhs: Double) { x *= rhs; y *= rhs }
    var magnitudeSquared: Double { x * x + y * y }
}

private struct MotionPoint: Animatable {
    var vector: MotionVector
    var animatableData: MotionVector {
        get { vector }
        set { vector = newValue }
    }
}

private func restart<V, K: Keyframes>(
    _ previous: KeyframeTimeline<V>, time: Double,
    @KeyframesBuilder<V> _ content: (V) -> K
) -> KeyframeTimeline<V> where K.Value == V {
    let value = previous.value(time: time)
    #if OMNIKIT_KEYFRAME_MOTION_BASELINE
    // Reproduce the original animator's construction path.
    return KeyframeTimeline(initialValue: value) { content(value) }
    #else
    return KeyframeTimeline(initialValue: value, inheritedVelocity: previous.velocitySnapshot(time: time)) {
        content(value)
    }
    #endif
}

@main
struct KeyframeInterruptionMotionTest {
    static func main() {
        var failures: [String] = []
        let epsilon = 1e-6
        func check(_ actual: Double, _ expected: Double, _ title: String, tolerance: Double = 1e-3) {
            if !actual.isFinite || abs(actual - expected) > tolerance {
                failures.append("\(title): actual=\(actual), expected=\(expected)")
            }
        }
        func slope(_ timeline: KeyframeTimeline<Double>) -> Double {
            (timeline.value(time: epsilon) - timeline.value(time: 0)) / epsilon
        }

        let linear = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(10.0, duration: 1)
        }
        let interruptedLinear = restart(linear, time: 0.4) { _ in
            CubicKeyframe(20.0, duration: 1)
        }
        check(interruptedLinear.value(time: 0), 4, "linear interruption preserves value")
        check(slope(interruptedLinear), 10, "linear to cubic inherits velocity")

        let cubic = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(5.0, duration: 1, startVelocity: 2, endVelocity: 3)
        }
        let t = 0.4
        let expectedCubicVelocity = 6 * 5 * t * (1 - t) + 2 * (1 - 4 * t + 3 * t * t)
            + 3 * (3 * t * t - 2 * t)
        let interruptedCubic = restart(cubic, time: t) { _ in
            SpringKeyframe(-3.0, duration: 0.5, spring: Spring(response: 1, dampingRatio: 1))
        }
        check(interruptedCubic.value(time: 0), cubic.value(time: t), "cubic interruption preserves value")
        check(slope(interruptedCubic), expectedCubicVelocity, "cubic to spring inherits analytic derivative")

        let spring = Spring(response: 1, dampingRatio: 0.5)
        let springTimeline = KeyframeTimeline(initialValue: 0.0) {
            SpringKeyframe(5.0, duration: 1, spring: spring, startVelocity: 1)
        }
        let interruptedSpring = restart(springTimeline, time: 0.3) { _ in
            CubicKeyframe(8.0, duration: 1)
        }
        check(interruptedSpring.value(time: 0), springTimeline.value(time: 0.3), "spring interruption preserves value")
        check(slope(interruptedSpring), spring.velocity(target: 5.0, initialVelocity: 1, time: 0.3),
              "spring to cubic inherits sampled physical derivative")

        let explicit = restart(linear, time: 0.4) { _ in
            CubicKeyframe(20.0, duration: 1, startVelocity: 0)
        }
        check(slope(explicit), 0, "explicit cubic start velocity overrides previous motion")
        let explicitSpring = restart(linear, time: 0.4) { _ in
            SpringKeyframe(20.0, duration: 1, spring: spring, startVelocity: -2)
        }
        check(slope(explicitSpring), -2, "explicit spring start velocity overrides previous motion")
        let ended = restart(linear, time: linear.duration) { _ in
            CubicKeyframe(20.0, duration: 1)
        }
        check(slope(ended), 0, "completed previous timeline rests")
        let moved = restart(linear, time: 0.4) { _ in
            MoveKeyframe(5.0)
            CubicKeyframe(20.0, duration: 1)
        }
        check(moved.value(time: 0), 5, "explicit Move starts from specified target")
        check(slope(moved), 0, "move clears prior velocity")

        let priorRoot = KeyframeTimeline(initialValue: MotionRoot()) {
            KeyframeTrack(\.width) { LinearKeyframe(12, duration: 2) }
        }
        let newRoot = restart(priorRoot, time: 0.5) { _ in
            KeyframeTrack(\.width) { CubicKeyframe(20, duration: 1) }
            KeyframeTrack(\.height) { CubicKeyframe(30, duration: 1) }
        }
        let initialRoot = newRoot.value(time: 0)
        let nextRoot = newRoot.value(time: epsilon)
        check((nextRoot.width - initialRoot.width) / epsilon, 5, "matching track inherits velocity")
        check((nextRoot.height - initialRoot.height) / epsilon, 0,
              "untracked new property starts at rest rather than current height")
        precondition(initialRoot.untouched == "constant" && nextRoot.untouched == "constant")

        // Duplicate tracks targeting the same exact path use the final
        // competing track, consistent with the playback value.
        let competing = KeyframeTimeline(initialValue: MotionRoot()) {
            KeyframeTrack(\.width) { LinearKeyframe(12, duration: 2) }
            KeyframeTrack(\.width) { LinearKeyframe(22, duration: 2) }
            KeyframeTrack(\.height) { LinearKeyframe(13, duration: 2) }
        }
        let next = restart(competing, time: 0.5) { _ in
            KeyframeTrack(\.width) { CubicKeyframe(30, duration: 1) }
            KeyframeTrack(\.height) { CubicKeyframe(30, duration: 1) }
        }
        let nextStart = next.value(time: 0)
        let nextSample = next.value(time: epsilon)
        check((nextSample.width - nextStart.width) / epsilon, 10, "last duplicate track wins")
        check((nextSample.height - nextStart.height) / epsilon, 3, "independent second track inherits")

        let vector = KeyframeTimeline(initialValue: MotionPoint(vector: .init(x: 2, y: -3))) {
            LinearKeyframe(MotionPoint(vector: .init(x: 12, y: 5)), duration: 2)
        }
        let vectorRestart = restart(vector, time: 0.6) { _ in
            CubicKeyframe(MotionPoint(vector: .init(x: 30, y: -15)), duration: 1)
        }
        var vectorSlope = vectorRestart.value(time: epsilon).vector - vectorRestart.value(time: 0).vector
        vectorSlope.scale(by: 1 / epsilon)
        check(vectorSlope.x, 5, "vector x inherits")
        check(vectorSlope.y, 4, "vector y inherits")

        if failures.isEmpty {
            print("KEYFRAME_INTERRUPTION_MOTION_PASS linear,cubic,spring=continuous override=preserved stop=zero move=zero independent=matched vector=matched")
        } else {
            for failure in failures { print(failure) }
            print("KEYFRAME_INTERRUPTION_MOTION_FAIL count=\(failures.count)")
            exit(1)
        }
    }
}
