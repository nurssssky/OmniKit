import Foundation
import SwiftUI

private struct SpringPlane: VectorArithmetic {
    var x: Double
    var y: Double
    static let zero = Self(x: 0, y: 0)
    static func + (lhs: Self, rhs: Self) -> Self { Self(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: Self, rhs: Self) -> Self { Self(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    mutating func scale(by rhs: Double) { x *= rhs; y *= rhs }
    var magnitudeSquared: Double { x * x + y * y }
}

@main
struct SpringEdgeProbe {
    static func undampedThresholds() {
        let spring = Spring(mass: 1, stiffness: 1, damping: 0)
        var failures: [String] = []
        func check(_ actual: Double, _ expected: Double, _ label: String) {
            if actual != expected { failures.append(label) }
        }
        // The scalar residual is -x*cos(t) + v*sin(t), with exact peak hypot(x,v).
        for sign in [-1.0, 1] {
            let v = sign * 0.0005
            check(spring.settlingDuration(target: 0.0008, initialVelocity: v, epsilon: 0.001), 0, "scalar inside")
            check(spring.settlingDuration(target: 0.0008, initialVelocity: v, epsilon: 0.0009), .infinity, "scalar outside")
        }
        check(spring.settlingDuration(target: 0.0, initialVelocity: 1, epsilon: 1), 0, "single-axis boundary")
        let fast = Spring(mass: 4, stiffness: 36, damping: 0) // angular frequency 3
        let circle = SpringPlane(x: 0.8, y: 0)
        let across = SpringPlane(x: 0, y: 2.4)
        check(fast.settlingDuration(target: circle, initialVelocity: across, epsilon: 0.81), 0, "perpendicular inside")
        check(fast.settlingDuration(target: circle, initialVelocity: across, epsilon: 0.79), .infinity, "perpendicular outside")
        let parallel = SpringPlane(x: 2.4, y: 0)
        check(fast.settlingDuration(target: circle, initialVelocity: parallel, epsilon: 1.0), .infinity, "parallel outside")

        // Columns (0.6,0.4) and (-0.8,0.3) equal diag(1,0.5) times a rotation.
        // Over all phases this traces a rotated parameterization of the unit semimajor ellipse.
        let target = SpringPlane(x: -0.6, y: -0.4)
        let velocity = SpringPlane(x: -2.4, y: 0.9)
        let peakTime = (2 * Double.pi - acos(0.6)) / 3
        let atPeak = fast.value(target: target, initialVelocity: velocity, time: peakTime) - target
        precondition(abs(atPeak.magnitudeSquared - 1) < 1e-12)
        check(fast.settlingDuration(target: target, initialVelocity: velocity, epsilon: 1.01), 0, "ellipse inside")
        check(fast.settlingDuration(target: target, initialVelocity: velocity, epsilon: 0.99), .infinity, "ellipse outside")
        if !failures.isEmpty { print("SPRING_UNDAMPED_THRESHOLD_FAIL", failures); exit(1) }
        print("SPRING_UNDAMPED_THRESHOLD_PASS scalar=both_signs vectors=perpendicular,parallel,ellipse")
    }
    static func main() {
        for bounce in [-1.0, -0.9, -0.5, 0, 0.2, 0.9, 1] {
            let spring = Spring(duration: 0.8, bounce: bounce)
            precondition(abs(spring.duration - 0.8) < 1e-12)
            precondition(abs(spring.bounce - bounce) <= 2e-6)
            precondition(spring.mass.isFinite && spring.stiffness.isFinite && spring.damping.isFinite)
        }

        let critical = Spring(response: 1, dampingRatio: 1)
        let below = Spring(response: 1, dampingRatio: 1 - 1e-10)
        let above = Spring(response: 1, dampingRatio: 1 + 1e-10)
        for t in [1e-8, 0.001, 0.07, 0.25, 1, 1000] {
            let value = critical.value(target: 2.0, initialVelocity: -0.25, time: t)
            let velocity = critical.velocity(target: 2.0, initialVelocity: -0.25, time: t)
            precondition(abs(below.value(target: 2.0, initialVelocity: -0.25, time: t) - value) < 1e-8)
            precondition(abs(above.value(target: 2.0, initialVelocity: -0.25, time: t) - value) < 1e-8)
            precondition(abs(below.velocity(target: 2.0, initialVelocity: -0.25, time: t) - velocity) < 1e-8)
            precondition(abs(above.velocity(target: 2.0, initialVelocity: -0.25, time: t) - velocity) < 1e-8)
        }

        for ratio in [0.0, 1e-8, 0.25, 1, 2, 1000, 1e6] {
            let spring = Spring(response: 1, dampingRatio: ratio)
            let total = 0.4
            var value = 0.0, velocity = 0.25
            for _ in 0..<40 {
                spring.update(value: &value, velocity: &velocity, target: 2.0, deltaTime: total / 40)
            }
            precondition(value.isFinite && velocity.isFinite)
            precondition(abs(value - spring.value(target: 2.0, initialVelocity: 0.25, time: total)) < 1e-8)
            precondition(abs(velocity - spring.velocity(target: 2.0, initialVelocity: 0.25, time: total)) < 1e-8)
            let settled = spring.settlingDuration(target: 2.0, initialVelocity: 0.25, epsilon: 0.001)
            if ratio == 0 {
                precondition(settled.isInfinite)
            } else {
                precondition(settled.isFinite && settled > 0)
                for delta in [0.0, 0.1, 1, 10] {
                    let residual = spring.value(target: 2.0, initialVelocity: 0.25, time: settled + delta) - 2
                    precondition(abs(residual) <= 0.001000001, "ratio \(ratio), residual \(residual)")
                }
            }
        }
        undampedThresholds()
        print("SPRING_EDGE_PASS bounce=7 critical=continuous damping=0...1e6 integration=40 settling=bounded")
    }
}
