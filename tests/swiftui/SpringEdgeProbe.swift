import Foundation
import SwiftUI

@main
struct SpringEdgeProbe {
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
        print("SPRING_EDGE_PASS bounce=7 critical=continuous damping=0...1e6 integration=40 settling=bounded")
    }
}
