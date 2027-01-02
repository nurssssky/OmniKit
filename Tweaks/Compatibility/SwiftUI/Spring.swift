import Foundation
import SwiftUI

public struct Spring: Hashable, Sendable {
    public let mass: Double
    public let stiffness: Double
    public let damping: Double

    public init(duration: TimeInterval = 0.5, bounce: Double = 0) {
        let clamped = min(max(bounce, -0.999999), 1)
        let ratio = clamped >= 0 ? 1 - clamped : 1 / (1 + clamped)
        self.init(response: duration, dampingRatio: ratio)
    }

    // The named presets add their documented base bounce to the caller's
    // adjustment. Keep them client-emitted: only the existing duration/bounce
    // initializer is needed in the backport library.
    @_alwaysEmitIntoClient
    public static var smooth: Spring { smooth() }

    @_alwaysEmitIntoClient
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Spring {
        Spring(duration: duration, bounce: extraBounce)
    }

    @_alwaysEmitIntoClient
    public static var snappy: Spring { snappy() }

    @_alwaysEmitIntoClient
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Spring {
        Spring(duration: duration, bounce: 0.15 + extraBounce)
    }

    @_alwaysEmitIntoClient
    public static var bouncy: Spring { bouncy() }

    @_alwaysEmitIntoClient
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Spring {
        Spring(duration: duration, bounce: 0.3 + extraBounce)
    }

    public init(response: Double, dampingRatio: Double) {
        let frequency = 2 * Double.pi / max(response, 1e-6)
        self.init(mass: 1, stiffness: frequency * frequency,
                  damping: 2 * frequency * max(0, dampingRatio), allowOverDamping: true)
    }

    public init(mass: Double = 1, stiffness: Double, damping: Double, allowOverDamping: Bool = false) {
        self.mass = max(mass, 1e-12)
        self.stiffness = max(stiffness, 1e-12)
        let critical = 2 * Self.geometricMean(self.mass, self.stiffness)
        self.damping = max(0, allowOverDamping ? damping : min(damping, critical))
    }

    private static func geometricMean(_ lhs: Double, _ rhs: Double) -> Double {
        let product = lhs * rhs
        // Keep ordinary arithmetic unchanged, but split the roots
        // when the product overflows before the result should.
        return product.isNormal ? sqrt(product) : sqrt(lhs) * sqrt(rhs)
    }

    private var frequency: Double {
        let squared = stiffness / mass
        // Taking the square root first avoids losing precision or
        // overflowing an intermediate ratio of finite coefficients.
        return squared.isNormal ? sqrt(squared) : sqrt(stiffness) / sqrt(mass)
    }
    private var decay: Double {
        let doubled = 2 * mass
        // When 2*mass is finite, keep the existing single division
        // (including tiny nonzero damping). Otherwise mass is already
        // large enough that damping/mass cannot overflow.
        return doubled.isFinite ? damping / doubled : 0.5 * (damping / mass)
    }

    public var response: Double { 2 * .pi / frequency }
    public var duration: TimeInterval { response }
    public var dampingRatio: Double {
        let a = decay, w = frequency
        if a.isNormal && w.isNormal { return a / w }

        // decay can over/underflow even when the ratio is representable.
        // Divide by critical damping directly in that case, avoiding a
        // doubled denominator that itself cannot fit in Double.
        let root = Self.geometricMean(mass, stiffness)
        let critical = 2 * root
        return critical.isFinite ? damping / critical : 0.5 * (damping / root)
    }
    public var bounce: Double { dampingRatio <= 1 ? 1 - dampingRatio : 1 / dampingRatio - 1 }

    private func scaled<V: VectorArithmetic>(_ value: V, by factor: Double) -> V {
        var result = value
        result.scale(by: factor)
        return result
    }

    // Fundamental solutions of y'' + 2 decay y' + frequency² y = 0 for
    // displacement y relative to the target. Integrate exactly at any frame rate.
    private func coefficients(at time: TimeInterval) -> (cosine: Double, sine: Double) {
        let a = decay
        let w = frequency
        let delta = sqrt(abs((w - a) * (w + a)))
        if delta == 0 {
            let envelope = exp(-a * time)
            return (envelope, envelope * time)
        }
        if w > a {
            let envelope = exp(-a * time)
            return (envelope * cos(delta * time), envelope * sin(delta * time) / delta)
        }
        // Real roots. Rationalize the slow root to avoid cancellation and
        // use decaying exponentials to avoid cosh overflow at high damping.
        let slow = exp(-w * w / (a + delta) * time)
        let fast = exp(-(a + delta) * time)
        return ((slow + fast) / 2, -slow * expm1(-2 * delta * time) / (2 * delta))
    }

    public func update<V: VectorArithmetic>(value: inout V, velocity: inout V, target: V, deltaTime: TimeInterval) {
        guard deltaTime > 0 else { return }
        let displacement = value - target
        let (c, s) = coefficients(at: deltaTime)
        value = target + scaled(displacement, by: c + decay * s) + scaled(velocity, by: s)
        velocity = scaled(velocity, by: c - decay * s) - scaled(displacement, by: stiffness / mass * s)
    }

    public func value<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        var position = V.zero
        var velocity = initialVelocity
        update(value: &position, velocity: &velocity, target: target, deltaTime: time)
        return position
    }

    public func velocity<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        var position = V.zero
        var velocity = initialVelocity
        update(value: &position, velocity: &velocity, target: target, deltaTime: time)
        return velocity
    }

    public func force<V: VectorArithmetic>(target: V, position: V, velocity: V) -> V {
        scaled(target - position, by: stiffness) - scaled(velocity, by: damping)
    }

    public var settlingDuration: TimeInterval {
        settlingDuration(target: 1.0, epsilon: 0.001)
    }

    public func settlingDuration<V: VectorArithmetic>(
        target: V, initialVelocity: V = .zero, epsilon: Double
    ) -> TimeInterval {
        let distance = sqrt(target.magnitudeSquared)
        let speed = sqrt((initialVelocity - scaled(target, by: decay)).magnitudeSquared)
        if distance == 0 && speed == 0 { return 0 }
        guard epsilon > 0 else { return .infinity }

        // Bound the residual for every later time. Use the descending side
        // of the envelope so an early zero crossing never ends the animation.
        let w = frequency
        let a = decay
        if damping == 0 && w > 0 && w.isFinite {
            // The residual is u*cos(w*t) + v*sin(w*t), with u = -target
            // and v = initialVelocity/w. Every phase repeats forever.
            let sineLength = speed / w
            let scale = max(distance, sineLength)
            if !scale.isFinite || scale > epsilon { return .infinity }
            if distance + sineLength <= epsilon { return 0 }

            // max ||u*cos + v*sin||² is the largest eigenvalue of the
            // 2x2 Gram matrix. Normalize first; the sign of u changes
            // only the sign of the off-diagonal term, not the peak.
            let u = scaled(target, by: 1 / scale)
            let v = scaled(scaled(initialVelocity, by: 1 / w), by: 1 / scale)
            let uu = u.magnitudeSquared, vv = v.magnitudeSquared
            let twiceDot = ((u + v).magnitudeSquared - (u - v).magnitudeSquared) * 0.5
            let peak = sqrt(0.5 * (uu + vv + hypot(uu - vv, twiceDot)))
            return peak <= epsilon / scale ? 0 : .infinity
        }
        let delta = sqrt(abs((w - a) * (w + a)))
        let rate = a > w ? w * w / (a + delta) : a
        let limit = a > w ? 0.5 / delta : 1 / delta
        if rate == 0 { return distance + speed * limit <= epsilon ? 0 : .infinity }
        func envelope(_ time: Double) -> Double {
            (distance + speed * min(time, limit)) * exp(-rate * time)
        }
        var lower = speed == 0 ? 0 : min(limit, max(0, 1 / rate - distance / speed))
        if envelope(lower) <= epsilon { return 0 }
        var upper = max(lower, 1 / rate)
        while envelope(upper) > epsilon { upper *= 2 }
        for _ in 0..<48 {
            let mid = (lower + upper) / 2
            if envelope(mid) > epsilon {
                lower = mid
            } else {
                upper = mid
            }
        }
        return upper
    }
}
