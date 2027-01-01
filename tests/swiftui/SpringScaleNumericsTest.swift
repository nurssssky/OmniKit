import Foundation
import SwiftUI

@main
struct SpringScaleNumericsTest {
    static func main() {
        var failures: [String] = []
        func check(_ actual: Double, _ expected: Double, _ title: String, tolerance: Double = 1e-12) {
            if !actual.isFinite || abs(actual - expected) > tolerance {
                failures.append("\(title): actual=\(actual), expected=\(expected)")
            }
        }

        // Scaling all three physical coefficients by the same positive
        // factor leaves the differential equation, damping ratio, response,
        // and trajectory unchanged, even if an intermediate product would
        // overflow a Double.
        let reference = Spring(mass: 1, stiffness: 1, damping: 1, allowOverDamping: true)
        for factor in [1e-12, 1e-9, 1e-6, 1.0, 1e100, 1e200, 1e300, 1e308] {
            let scaled = Spring(mass: factor, stiffness: factor, damping: factor, allowOverDamping: true)
            check(scaled.dampingRatio, reference.dampingRatio, "ratio factor=\(factor)")
            check(scaled.response, reference.response, "response factor=\(factor)")
            check(scaled.duration, reference.duration, "duration factor=\(factor)")
            check(scaled.bounce, reference.bounce, "bounce factor=\(factor)")
            check(scaled.settlingDuration, reference.settlingDuration, "settling factor=\(factor)")
            for t in [0.001, 0.1, 0.7, 1, 4] {
                check(scaled.value(target: 1.0, initialVelocity: 0.2, time: t),
                      reference.value(target: 1.0, initialVelocity: 0.2, time: t),
                      "value factor=\(factor) t=\(t)")
                check(scaled.velocity(target: 1.0, initialVelocity: 0.2, time: t),
                      reference.velocity(target: 1.0, initialVelocity: 0.2, time: t),
                      "velocity factor=\(factor) t=\(t)")
            }
        }

        // The mathematically representable critical damping must be
        // enforced even when mass*stiffness itself cannot be represented.
        for factor in [1e-12, 1e-9, 1e-6, 1.0, 1e100, 1e200, 1e300] {
            let clamped = Spring(mass: factor, stiffness: factor, damping: 10 * factor)
            check(clamped.damping / factor, 2, "critical clamp factor=\(factor)")
            check(clamped.dampingRatio, 1, "critical ratio factor=\(factor)")
            let unrestricted = Spring(mass: factor, stiffness: factor, damping: 10 * factor,
                                      allowOverDamping: true)
            check(unrestricted.damping / factor, 10, "overdamped opt-in factor=\(factor)")
            check(unrestricted.dampingRatio, 5, "overdamped ratio factor=\(factor)")
        }

        // Preserve the existing nonzero behavior when damping is
        // subnormal and halving the numerator would round to zero.
        let tiny = Spring(mass: 1e-12, stiffness: 1e-12,
                          damping: Double.leastNonzeroMagnitude, allowOverDamping: true)
        let expectedTiny = Double.leastNonzeroMagnitude / (2 * 1e-12)
        check(tiny.dampingRatio / expectedTiny, 1, "tiny damping must not underflow early")
        // Conversely, halving damping/mass after an overflowing ratio
        // is not safe for a small mass; ordinary finite 2*mass is kept.
        let high = Spring(mass: 0.75, stiffness: 0.75,
                          damping: Double.greatestFiniteMagnitude, allowOverDamping: true)
        check(high.dampingRatio / (Double.greatestFiniteMagnitude / 1.5), 1,
              "large damping must retain a representable decay")

        if failures.isEmpty {
            print("SPRING_SCALE_NUMERICS_PASS common_factor=1e-12...1e308 critical_clamp=1e300 overdamping=preserved tiny=nonzero")
        } else {
            for failure in failures.prefix(12) { print(failure) }
            print("SPRING_SCALE_NUMERICS_FAIL count=\(failures.count)")
            exit(1)
        }
    }
}
