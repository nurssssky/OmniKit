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
        return 3.0 * u * u * p1x + 6.0 * u * t * (p2x - p1x) + 3.0 * t * t * (1.0 - p2x)
    }

    private func sampleY(at t: Double) -> Double {
        let u = 1.0 - t
        return 3.0 * u * u * t * p1y + 3.0 * u * t * t * p2y + t * t * t
    }

    private func solveParameter(forX x: Double) -> Double {
        var t = x
        for _ in 0..<8 {
            let err = sampleX(at: t) - x
            if abs(err) < 1e-12 { return t }
            let dx = sampleDerivativeX(at: t)
            if abs(dx) < 1e-7 { break }
            t -= err / dx
            if t < 0.0 || t > 1.0 { break }
        }
        var lo = 0.0
        var hi = 1.0
        t = x
        for _ in 0..<48 {
            let cur = sampleX(at: t)
            if abs(cur - x) < 1e-12 { return t }
            if cur < x {
                lo = t
            } else {
                hi = t
            }
            t = 0.5 * (lo + hi)
        }
        return t
    }
}

public extension Animation {
    static func timingCurve(_ curve: UnitCurve, duration: TimeInterval) -> Animation {
        .timingCurve(curve.p1x, curve.p1y, curve.p2x, curve.p2y, duration: duration)
    }
}
