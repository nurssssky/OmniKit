import SwiftUI

extension SwiftUIClient {
    static func verifySpring() {
        let w = 2 * Double.pi
        let critical = Spring(response: 1, dampingRatio: 1)
        precondition(critical == Spring(duration: 1, bounce: 0))
        precondition(critical.response == 1 && critical.dampingRatio == 1)
        precondition(critical.mass == 1 && critical.stiffness == w * w && critical.damping == 2 * w)
        let expected = 1 - (1 + w * 0.25) * exp(-w * 0.25)
        precondition(abs(critical.value(target: 1.0, time: 0.25) - expected) < 1e-10)
        precondition(abs(critical.velocity(target: 1.0, time: 0.25) - 0.25 * w * w * exp(-w * 0.25)) < 1e-10)
        let undamped = Spring(mass: 2, stiffness: 2 * w * w, damping: 0)
        precondition(abs(undamped.value(target: 1.0, time: 0.5) - 2) < 1e-10)
        precondition(abs(undamped.velocity(target: 1.0, time: 0.25) - w) < 1e-10)
        precondition(undamped.settlingDuration.isInfinite)
        precondition(critical.settlingDuration(target: 0.0, epsilon: 0.01) == 0)
        precondition(critical.force(target: 2.0, position: 1, velocity: 3) == w * w - 6 * w)

        let over = Spring(duration: 1, bounce: -0.5)
        precondition(over.dampingRatio == 2 && over.bounce == -0.5)
        precondition(over.value(target: 1.0, time: 0.25) < expected)
        precondition(over.value(target: 1.0, time: 1000).isFinite)
        precondition(Spring(stiffness: 9, damping: 10).damping == 6)
        precondition(Spring(stiffness: 9, damping: 10, allowOverDamping: true).damping == 10)
        for spring in [Spring.bouncy, critical, over] {
            let time = 0.4
            var value = AnimatablePair<Double, Double>(0, 0)
            var velocity = AnimatablePair<Double, Double>(0.5, -0.5)
            let target = AnimatablePair<Double, Double>(2, -2)
            let predicted = spring.value(target: target, initialVelocity: velocity, time: time)
            let predictedVelocity = spring.velocity(target: target, initialVelocity: velocity, time: time)
            for _ in 0..<40 {
                spring.update(value: &value, velocity: &velocity, target: target, deltaTime: time / 40)
            }
            precondition((predicted - value).magnitudeSquared < 1e-18)
            precondition((predictedVelocity - velocity).magnitudeSquared < 1e-18)
            precondition(value.first == -value.second)
            let end = spring.settlingDuration(target: target, initialVelocity: .zero, epsilon: 0.001)
            precondition(end > 0 && end < 10)
            for step in 0...12 {
                let residual = spring.value(target: target, time: end + Double(step) / 20) - target
                precondition(residual.magnitudeSquared <= 1.00001e-6)
            }
        }
        let a = Animation.spring(critical, blendDuration: 0.02)
        let b = Animation.spring(response: 1, dampingFraction: 1, blendDuration: 0.02)
        precondition(a == b)
        precondition(Animation.interpolatingSpring(critical, initialVelocity: 1) ==
                     .interpolatingSpring(mass: 1, stiffness: w * w, damping: 2 * w, initialVelocity: 1))
        print("SWIFTUI_SPRING_PASS analytic=ok vectorSteps=40 damping=under,critical,over animation=equal")
    }

    static func verifyCurve() {
        let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.25, y: 0.1),
                                     endControlPoint: UnitPoint(x: 0.75, y: 0.9))
        precondition(abs(curve.velocity(at: 0) - 0.4) < 1e-8)
        precondition(abs(curve.velocity(at: 0.5) - 1.2) < 1e-8)
        precondition(UnitCurve.linear.velocity(at: 0) == 1 && UnitCurve.linear.velocity(at: 1) == 1)
        precondition(UnitCurve.easeOut.velocity(at: 0).isFinite && UnitCurve.easeIn.velocity(at: 1).isFinite)
        precondition(curve.inverse.inverse == curve)
        for step in 1...19 {
            let x = Double(step) / 20
            let y = curve.value(at: x)
            precondition(abs(curve.inverse.value(at: y) - x) < 1e-8)
            let slope = (curve.value(at: x + 1e-5) - curve.value(at: x - 1e-5)) / 2e-5
            precondition(abs(curve.velocity(at: x) - slope) < 1e-5)
        }
        precondition(Animation.timingCurve(curve, duration: 0.3) == .timingCurve(0.25, 0.1, 0.75, 0.9, duration: 0.3))
        print("SWIFTUI_CURVE_PASS inverse=19 derivative=19 endpoints=ok")
    }
}
