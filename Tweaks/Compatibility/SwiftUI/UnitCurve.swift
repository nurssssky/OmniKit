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
        let (t, u) = parameters(forX: min(1, max(0, progress)))
        let dx = sampleDerivativeX(at: t, complement: u)
        let dy = inverse.sampleDerivativeX(at: t, complement: u)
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

        let (t, u) = parameters(forX: progress)
        return sampleY(at: t, complement: u)
    }

    private func sampleX(at t: Double) -> Double {
        let u = 1.0 - t
        return 3.0 * u * u * t * p1x + 3.0 * u * t * t * p2x + t * t * t
    }

    private func sampleDerivativeX(at t: Double, complement u: Double) -> Double {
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

    private func sampleY(at t: Double, complement u: Double) -> Double {
        return 3.0 * u * u * t * p1y + 3.0 * u * t * t * p2y + t * t * t
    }

    private func parameters(forX x: Double) -> (t: Double, u: Double) {
        // Keep the solution in the coordinate system in which it was
        // found. Near the end, 1−u can round to 1 even though u is nonzero
        // and essential for the endpoint tangent.
        // Near a flat middle, reflecting (e.g. 1−2⁻⁵⁴) can round
        // away a control offset. Use the original controls on both sides.
        let centered = p1x > p2x && x >= 0.25 && x <= 0.75
        if x > 0.5 && !centered {
            let reflected = UnitCurve(p1x: 1 - p2x, p1y: 1 - p2y,
                                      p2x: 1 - p1x, p2y: 1 - p1y)
            let u = reflected.solveParameter(forX: 1 - x)
            return (1 - u, u)
        }
        let t = solveParameter(forX: x, centered: centered)
        return (t, 1 - t)
    }

    private func solveParameter(forX x: Double, centered: Bool = false) -> Double {
        if x <= 0 { return 0 }
        guard x.isFinite else { return .nan }

        // Two valid degeneracies have simple exact inverses.
        if p1x == 0 && p2x == 0 { return cbrt(x) }
        if p1x == 1 && p2x == 0 {
            // With q = 2t−1, q³ = 2x−1. The direct (1+q)/2 loses
            // small t to cancellation; factor 1+q³ instead.
            let q = cbrt(2 * x - 1)
            return x / (1 - q + q * q)
        }

        func residual(at t: Double) -> Double {
            guard centered else { return sampleX(at: t) - x }
            // Separate the polynomial with controls (1,0) from their
            // offsets. Evaluating x(t) first rounds it to 0.5 throughout
            // a neighborhood when the derivative is almost zero.
            let u = 1 - t, d = t - 0.5
            let correction = 3 * u * t * ((p1x - 1) * u + p2x * t)
            return ((0.5 - x) + 4 * d * d * d) + correction
        }

        // An absolute error in x is not an error in the curve parameter
        // when the x derivative is small. Keep a monotonic bracket and
        // stop only on exact floating-point evaluation or an exhausted
        // parameter bracket, not a fixed x residual.
        var lo = 0.0
        var hi = 1.0
        var t = x
        for _ in 0..<8 {
            let error = residual(at: t)
            if error == 0 { return t }
            if error < 0 { lo = t } else { hi = t }
            let derivative = sampleDerivativeX(at: t, complement: 1 - t)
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
            let error = residual(at: midpoint)
            if error == 0 { return midpoint }
            if error < 0 { lo = midpoint } else { hi = midpoint }
        }
        return lo + (hi - lo) * 0.5
    }
}

public extension Animation {
    static func timingCurve(_ curve: UnitCurve, duration: TimeInterval) -> Animation {
        .timingCurve(curve.p1x, curve.p1y, curve.p2x, curve.p2y, duration: duration)
    }
}
