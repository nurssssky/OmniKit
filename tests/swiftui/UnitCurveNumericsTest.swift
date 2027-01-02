import Foundation
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

@main
struct UnitCurveNumericsTest {
    static func main() {
        var failures: [String] = []
        func check(_ actual: Double, _ expected: Double, _ title: String,
                   relative: Double = 1e-8, absolute: Double = 1e-13) {
            let tolerance = max(absolute, relative * abs(expected))
            if !actual.isFinite || abs(actual - expected) > tolerance {
                failures.append("\(title): actual=\(actual), expected=\(expected), tolerance=\(tolerance)")
            }
        }

        func curve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> UnitCurve {
            UnitCurve.bezier(startControlPoint: UnitPoint(x: x1, y: y1),
                             endControlPoint: UnitPoint(x: x2, y: y2))
        }

        // y(t)=t; x(t)=t³. Both x control points at the left endpoint
        // are valid unit Bezier points, but the parametric derivative is
        // arbitrarily small near x=0.
        let left = curve(0, 1.0 / 3, 0, 2.0 / 3)
        for x in [1e-300, 1e-30, 1e-16, 1e-13, 1e-10, 1e-8, 1e-4, 0.2] {
            let t = cbrt(x)
            check(left.value(at: x), t, "left value x=\(x)", absolute: 0)
            check(left.velocity(at: x), 1 / (3 * t * t), "left slope x=\(x)", absolute: 0)
        }

        // Reflection: x(t)=1−(1−t)³; y(t)=t. Near x=1, solving the
        // complement avoids losing small x differences to cancellation.
        let right = curve(1, 1.0 / 3, 1, 2.0 / 3)
        for x in [0.8, 1 - 1e-4, 1 - 1e-8, 1 - 1e-10, 1 - 1e-13, 1.nextDown] {
            let u = cbrt(1 - x)
            check(right.value(at: x), 1 - u, "right value x=\(x)", relative: 1e-11)
            check(right.velocity(at: x), 1 / (3 * u * u), "right slope x=\(x)")
        }

        // The valid monotone cubic with x control points (1,0) has an
        // interior horizontal parametric tangent:
        // x(t)=1/2+4*(t−1/2)³; y(t)=t.
        let flatMiddle = curve(1, 1.0 / 3, 0, 2.0 / 3)
        for x in [0.5 - 1e-10, 0.5 - 1e-13, 0.5.nextDown, 0.5.nextUp, 0.5 + 1e-13, 0.5 + 1e-10] {
            let t = 0.5 + cbrt((x - 0.5) / 4)
            let slope = 1 / (12 * (t - 0.5) * (t - 0.5))
            check(flatMiddle.value(at: x), t, "middle value x=\(x)", relative: 1e-11)
            check(flatMiddle.velocity(at: x), slope, "middle slope x=\(x)", relative: 5e-5)
        }

        // A flat-middle cubic is well conditioned near the left end:
        // x(t)=3t−6t²+4t³, so the representable y=t must not vanish.
        for t in [1e-280, 1e-30, 1e-17, 1e-14, 1e-10] {
            let x = t * (3 + t * (-6 + 4 * t))
            check(flatMiddle.value(at: x), t, "flat-middle left t=\(t)", relative: 1e-12, absolute: 0)
        }

        // x(t)=t³; y(t)=1−(1−t)³, so dy/dx=((1−t)/t)².
        // Recover 1−t by factoring 1−x = (1−t)(1+t+t²):
        // when t rounds to one, its complement is still representable.
        let flatEnd = curve(0, 1, 0, 1)
        for x in [1 - 1e-9, 1 - 1e-13, 1.nextDown.nextDown, 1.nextDown] {
            let t = cbrt(x)
            let u = (1 - x) / (1 + t + t*t)
            check(flatEnd.velocity(at: x), (u/t)*(u/t), "flat-end slope x=\(x)",
                  relative: 1e-11, absolute: 0)
        }

        // A tiny departure from x controls (1,0) shifts the almost-flat
        // midpoint measurably. References use 310 bisections of the
        // Bernstein polynomial in 100-digit decimal, then its derivative;
        // the inputs below are exactly representable.
        let nearFlat: [(Double, Double, Double, Double, Double)] = [
            (1, 0x1p-54, 0.5, 0.4999982670607629, 27749271237.563896),
            (1, 0x1p-54, 0.5.nextDown, 0.49999732776835515, 11669986069.76049),
            (1, 0x1p-54, 0.5.nextUp, 0.5000028252551849, 10440065032.869505),
            (1.nextDown, 0, 0.5, 0.5000021833659675, 17480950724.988937),
            (1, 0x1p-45, 0.5, 0.4999861365982216, 433585869.48908746),
            (1, 0x1p-39, 0.5, 0.4999445479306793, 27099868.21495929),
        ]
        for (x1, x2, x, t, slope) in nearFlat {
            let almost = curve(x1, 1.0 / 3, x2, 2.0 / 3)
            check(almost.value(at: x), t, "almost-flat value x1=\(x1) x2=\(x2) x=\(x)",
                  relative: 1e-14)
            check(almost.velocity(at: x), slope, "almost-flat slope x1=\(x1) x2=\(x2) x=\(x)",
                  relative: 1e-9)
        }

        // Non-special case: x(t)=.75*t²+.25*t³. Derivative =1.5*t+.75*t².
        // Generate progress from known t, avoiding an independent inverse solver.
        let quadraticStart = curve(0, 1.0 / 3, 0.25, 2.0 / 3)
        for t in [1e-12, 1e-8, 1e-6, 1e-4, 0.2, 0.5, 0.8] {
            let x = 0.75 * t * t + 0.25 * t * t * t
            let slope = 1 / (1.5 * t + 0.75 * t * t)
            check(quadraticStart.value(at: x), t, "quadratic value t=\(t)", absolute: 0)
            check(quadraticStart.velocity(at: x), slope, "quadratic slope t=\(t)", absolute: 0)
        }

        // Typical curve and presets retain existing inverse / derivative
        // behavior while pathological inputs use stable parameter convergence.
        let standard = curve(0.25, 0.1, 0.75, 0.9)
        for i in 1...19 {
            let x = Double(i) / 20
            check(standard.inverse.value(at: standard.value(at: x)), x, "inverse roundtrip \(i)")
            let slope = (standard.value(at: x + 1e-5) - standard.value(at: x - 1e-5)) / 2e-5
            check(standard.velocity(at: x), slope, "derivative \(i)", relative: 1e-5)
        }
        check(UnitCurve.linear.value(at: 0.25), 0.25, "linear value")
        check(UnitCurve.linear.velocity(at: 0), 1, "linear slope start")
        check(UnitCurve.linear.velocity(at: 1), 1, "linear slope end")
        check(standard.velocity(at: 0), 0.4, "control slope start")
        check(standard.velocity(at: 0.5), 1.2, "control slope middle")
        if !UnitCurve.easeOut.velocity(at: 0).isFinite { failures.append("easeOut start tangent") }
        if !UnitCurve.easeIn.velocity(at: 1).isFinite { failures.append("easeIn end tangent") }

        if failures.isEmpty {
            print("UNIT_CURVE_NUMERICS_PASS flat=left,right,interior quadratic=ok inverse=19 derivative=19")
        } else {
            for failure in failures.prefix(12) { print(failure) }
            print("UNIT_CURVE_NUMERICS_FAIL count=\(failures.count)")
            exit(1)
        }
    }
}
