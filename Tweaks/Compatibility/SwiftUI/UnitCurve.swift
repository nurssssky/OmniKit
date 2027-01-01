import Foundation
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct UnitCurve: Hashable, Sendable {
    fileprivate let p1x: Double
    fileprivate let p1y: Double
    fileprivate let p2x: Double
    fileprivate let p2y: Double

    public init(p1x: Double, p1y: Double, p2x: Double, p2y: Double) {
        self.p1x = p1x
        self.p1y = p1y
        self.p2x = p2x
        self.p2y = p2y
    }

    public static let linear = UnitCurve(p1x: 0.0, p1y: 0.0, p2x: 1.0, p2y: 1.0)
    public static let easeIn = UnitCurve(p1x: 0.42, p1y: 0.0, p2x: 1.0, p2y: 1.0)
    public static let easeOut = UnitCurve(p1x: 0.0, p1y: 0.0, p2x: 0.58, p2y: 1.0)
    public static let easeInOut = UnitCurve(p1x: 0.42, p1y: 0.0, p2x: 0.58, p2y: 1.0)

    public static func bezier(startControlPoint start: UnitPoint, endControlPoint end: UnitPoint) -> UnitCurve {
        UnitCurve(p1x: Double(start.x), p1y: Double(start.y), p2x: Double(end.x), p2y: Double(end.y))
    }

    public var inverse: UnitCurve {
        UnitCurve(p1x: p1y, p1y: p1x, p2x: p2y, p2y: p2x)
    }

    public func velocity(at progress: Double) -> Double {
        if p1x == p1y && p2x == p2y { return 1 }
        let t = solveParameter(forX: min(1, max(0, progress)))
        let dx = sampleDerivativeX(at: t)
        let dy = inverse.sampleDerivativeX(at: t)
        if dx != 0 || dy != 0 { return dy / dx }
        // Coincident control and end points have zero parametric speed.
        // The next distinct control point still determines the tangent.
        if t == 0 { return p2x == 0 && p2y == 0 ? 1 : p2y / p2x }
        if t == 1 { return p1x == 1 && p1y == 1 ? 1 : (1 - p1y) / (1 - p1x) }
        return 1
    }

    public func value(at progress: Double) -> Double {
        if progress <= 0.0 { return 0.0 }
        if progress >= 1.0 { return 1.0 }
        if p1x == p1y && p2x == p2y { return progress }

        let t = solveParameter(forX: progress)
        return sampleY(at: t)
    }

    private func sampleX(at t: Double) -> Double {
        let u = 1.0 - t
        return 3.0 * u * u * t * p1x + 3.0 * u * t * t * p2x + t * t * t
    }

    private func sampleDerivativeX(at t: Double) -> Double {
        let u = 1.0 - t
        if p1x > p2x {
            // Equivalent nonnegative terms for valid unit controls. In
            // particular x controls (1, 0) give 3*(1−2t)² without
            // cancellation between three nearly equal terms.
            let difference = u - t
            return 3 * ((p1x - p2x) * difference * difference
                        + p2x * u * u + (1 - p1x) * t * t)
        }
        return 3 * (p1x * u * u + 2 * (p2x - p1x) * u * t + (1 - p2x) * t * t)
    }

    private func sampleY(at t: Double) -> Double {
        let u = 1.0 - t
        return 3.0 * u * u * t * p1y + 3.0 * u * t * t * p2y + t * t * t
    }

    private func solveParameter(forX x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        guard x.isFinite else { return .nan }

        // Two valid degeneracies have simple exact inverses.
        if p1x == 0 && p2x == 0 { return cbrt(x) }
        if p1x == 1 && p2x == 0 { return 0.5 + cbrt((x - 0.5) / 4) }

        // Solve the reflected polynomial on the left half to avoid
        // evaluating x(t) almost equal to 1 and losing the small difference.
        if x > 0.5 {
            let reflected = UnitCurve(p1x: 1 - p2x, p1y: 1 - p2y,
                                      p2x: 1 - p1x, p2y: 1 - p1y)
            return 1 - reflected.solveParameter(forX: 1 - x)
        }

        // An absolute error in x is not an error in the curve parameter
        // when the x derivative is small. Keep a monotonic bracket and
        // stop only on exact floating-point evaluation or an exhausted
        // parameter bracket, not a fixed x residual.
        var lo = 0.0
        var hi = 1.0
        var t = x
        for _ in 0..<8 {
            let error = sampleX(at: t) - x
            if error == 0 { return t }
            if error < 0 { lo = t } else { hi = t }
            let derivative = sampleDerivativeX(at: t)
            guard derivative > 0 else { break }
            let next = t - error / derivative
            // Assess convergence in parameter space, at local
            // floating-point precision, rather than a fixed x error.
            if next == t { return t }
            guard next > lo, next < hi else { break }
            if abs(next - t) <= 4 * max(t.ulp, next.ulp) { return next }
            t = next
        }
        // Usually fewer than 53 iterations, and much fewer after Newton
        // steps. The wider bound also covers the exponent range of tiny
        // positive Double values without rejecting legitimate progress.
        for _ in 0..<1075 {
            let midpoint = lo + (hi - lo) * 0.5
            if midpoint == lo || midpoint == hi { return midpoint }
            let current = sampleX(at: midpoint)
            if current == x { return midpoint }
            if current < x { lo = midpoint } else { hi = midpoint }
        }
        return lo + (hi - lo) * 0.5
    }
}

public extension Animation {
    static func timingCurve(_ curve: UnitCurve, duration: TimeInterval) -> Animation {
        .timingCurve(curve.p1x, curve.p1y, curve.p2x, curve.p2y, duration: duration)
    }
}
