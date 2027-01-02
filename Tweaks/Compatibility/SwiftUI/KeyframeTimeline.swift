import SwiftUI

private func scaled<Vector: VectorArithmetic>(_ value: Vector, by factor: Double) -> Vector {
    var result = value
    result.scale(by: factor)
    return result
}

// Compute the linear leg without letting the difference of two finite
// endpoints overflow. A squared norm can overflow well before an actual
// component does, so also try a rescaled norm before choosing the fallback.
private struct LinearDisplacement<Vector: VectorArithmetic> {
    let from: Vector
    let to: Vector
    let delta: Vector
    let halfDelta: Vector?

    init(from: Vector, to: Vector) {
        self.from = from
        self.to = to
        let delta = to - from
        self.delta = delta
        if delta.magnitudeSquared.isFinite || scaled(delta, by: 0x1p-512).magnitudeSquared.isFinite {
            halfDelta = nil
        } else {
            halfDelta = scaled(to, by: 0.5) - scaled(from, by: 0.5)
        }
    }

    func value(at fraction: Double) -> Vector {
        if fraction == 0 { return from }
        if fraction == 1 { return to }
        if fraction > 0 && fraction < 1 {
            if halfDelta != nil {
                // Both weighted endpoints fit even when their full
                // difference does not.
                return scaled(from, by: 1 - fraction) + scaled(to, by: fraction)
            }
            // Work from the nearer endpoint to avoid cancellation as
            // an interpolation approaches a much smaller final value.
            if fraction > 0.5 { return to - scaled(delta, by: 1 - fraction) }
        }
        return from + scaled(delta, by: fraction)
    }

    func velocity(slope: Double) -> Vector {
        guard slope.isFinite, slope != 0 else { return .zero }
        // A small slope can bring the actual velocity back into range.
        // Leave the ordinary expression for factors >= 1 in magnitude.
        if let halfDelta, abs(slope) < 1 {
            return scaled(halfDelta, by: 2 * slope)
        }
        return scaled(delta, by: slope)
    }
}

// Only cubic interpolation uses these factored forms. Keep the existing
// linear curve and its velocity semantics independent.
private func cubicVelocity<Vector: VectorArithmetic>(
    _ displacement: LinearDisplacement<Vector>, numerator: Double,
    duration: Double, scale: Double = 1
) -> Vector {
    let half = displacement.halfDelta
    let vector = half ?? displacement.delta
    let factor = numerator * (half == nil ? scale : 2 * scale)
    guard factor != 0 else { return .zero }
    let slope = factor / duration
    if slope.isFinite && slope != 0 { return scaled(vector, by: slope) }
    if slope.isInfinite {
        // Divide by a larger duration, then restore the exponent after
        // applying the multiplier. A tiny displacement can keep the
        // actual derivative finite even if the scalar quotient overflows.
        return scaled(scaled(vector, by: factor / (duration * 0x1p512)), by: 0x1p512)
    }
    // A quotient that rounded to zero can similarly be lifted into
    // range before multiplying the vector. This path is used only for
    // underflow, so the lifted scalar cannot exceed the finite range.
    return scaled(scaled(vector, by: (factor * 0x1p1023) / duration), by: 0x1p-1023)
}

private func cubicFinite<Vector: VectorArithmetic>(_ value: Vector) -> Bool {
    // Squared norms overflow even for valid finite vectors. Retest
    // after scaling down before falling back to scaled accumulation.
    value.magnitudeSquared.isFinite || scaled(value, by: 0x1p-600).magnitudeSquared.isFinite
}

private struct CubicDisplacement<Vector: VectorArithmetic> {
    let displacement: LinearDisplacement<Vector>
    let v0: Vector
    let v1: Vector
    let duration: Double

    func value(at t: Double) -> Vector {
        if t == 0 { return displacement.from }
        if t == 1 { return displacement.to }
        let u = 1 - t
        let position: Vector
        if t <= 0.5 {
            position = displacement.value(at: t * t * (1 + 2 * u))
        } else {
            // The complement of smoothstep loses precision if formed
            // as 1-smoothstep. Evaluate it directly from the nearer end.
            let fraction = u * u * (1 + 2 * t)
            if displacement.halfDelta == nil {
                position = displacement.to - scaled(displacement.delta, by: fraction)
            } else {
                position = scaled(displacement.to, by: 1 - fraction)
                    + scaled(displacement.from, by: fraction)
            }
        }

        // Combine the signed tangent weights before multiplying by
        // duration. Equal opposing terms can cancel without overflow.
        let tangent = scaled(v0, by: u) - scaled(v1, by: t)
        let factor = duration * (t * u)
        let result = position + scaled(tangent, by: factor)
        if cubicFinite(result) { return result }
        // The tangent alone may be out of range while the sum with the
        // position is finite. Halve the two contributions before adding.
        return scaled(scaled(position, by: 0.5) + scaled(tangent, by: factor * 0.5), by: 2)
    }

    func velocity(at t: Double) -> Vector {
        if t == 0 { return v0 }
        if t == 1 { return v1 }
        let u = 1 - t
        let numerator = 6 * t * u
        let incoming = u * (1 - 3 * t)
        let outgoing = t * (3 * t - 2)
        let position = cubicVelocity(displacement, numerator: numerator, duration: duration)
        let tangent = scaled(v0, by: incoming) + scaled(v1, by: outgoing)
        let result = position + tangent
        if cubicFinite(result) { return result }
        return scaled(
            cubicVelocity(displacement, numerator: numerator, duration: duration, scale: 0.5)
            + (scaled(v0, by: incoming * 0.5) + scaled(v1, by: outgoing * 0.5)), by: 2)
    }
}

enum KeyframeInterpolation<Vector: VectorArithmetic> {
    case move
    case linear(UnitCurve)
    case cubic(Vector?, Vector?)
    case spring(Spring, Vector?)
}

public struct _ResolvedKeyframeTrackContent<Value: Animatable> {
    fileprivate typealias Vector = Value.AnimatableData
    private struct Frame {
        let target: Value
        let duration: TimeInterval
        let interpolation: KeyframeInterpolation<Vector>
    }

    private var frames: [Frame] = []

    mutating func append(_ target: Value, duration: TimeInterval,
                         interpolation: KeyframeInterpolation<Value.AnimatableData>) {
        frames.append(Frame(target: target, duration: duration.isFinite ? max(0, duration) : 0,
                            interpolation: interpolation))
    }

    // Match the slope at adjoining cubic segments with a central difference
    // unless the client specified a velocity at the join.
    private func tangent(after index: Int, from start: Vector) -> Vector {
        guard index + 1 < frames.count else { return .zero }
        let current = frames[index]
        let next = frames[index + 1]
        guard next.duration > 0 else { return .zero }
        switch next.interpolation {
        case .cubic(let explicit, _):
            if let explicit { return explicit }
            let displacement = LinearDisplacement(from: start, to: next.target.animatableData)
            let duration = current.duration + next.duration
            if duration.isFinite {
                return cubicVelocity(displacement, numerator: 1, duration: duration)
            }
            return cubicVelocity(displacement, numerator: 0.5,
                                 duration: current.duration * 0.5 + next.duration * 0.5)
        case .linear(let curve):
            let slope = curve.velocity(at: 0) / next.duration
            return LinearDisplacement(from: current.target.animatableData,
                                      to: next.target.animatableData).velocity(slope: slope)
        case .spring(_, let explicit): return explicit ?? .zero
        case .move: return .zero
        }
    }

    fileprivate func segments(from initial: Value, velocity: Value?) -> [Segment<Value>] {
        var segments: [Segment<Value>] = []
        var origin = initial
        var speed = velocity?.animatableData ?? .zero
        var time: TimeInterval = 0
        for (index, frame) in frames.enumerated() {
            let from = origin.animatableData
            let duration = frame.duration
            var nextOrigin = frame.target
            let sample: (TimeInterval) -> Vector
            let sampleVelocity: (TimeInterval) -> Vector
            if duration > 0 {
                switch frame.interpolation {
                case .linear(let curve):
                    let displacement = LinearDisplacement(from: from, to: frame.target.animatableData)
                    sample = { displacement.value(at: curve.value(at: $0 / duration)) }
                    sampleVelocity = { elapsed in
                        displacement.velocity(slope: curve.velocity(at: elapsed / duration) / duration)
                    }
                    speed = sampleVelocity(duration)
                case .cubic(let start, let end):
                    let v0 = start ?? speed
                    let v1 = end ?? tangent(after: index, from: from)
                    // Cubic Hermite tangents are velocities in units per second.
                    let cubic = CubicDisplacement(
                        displacement: LinearDisplacement(from: from, to: frame.target.animatableData),
                        v0: v0, v1: v1, duration: duration)
                    sample = { cubic.value(at: $0 / duration) }
                    sampleVelocity = { cubic.velocity(at: $0 / duration) }
                    speed = v1
                case .spring(let spring, let start):
                    let delta = frame.target.animatableData - from
                    let velocity = start ?? speed
                    sample = { from + spring.value(target: delta, initialVelocity: velocity, time: $0) }
                    sampleVelocity = { spring.velocity(target: delta, initialVelocity: velocity, time: $0) }
                    speed = sampleVelocity(duration)
                    if index + 1 < frames.count {
                        // A duration-limited spring may still be far from
                        // the nominal target. Continue the following segment
                        // from the actual presentation value and velocity at
                        // the boundary, rather than snapping to the target.
                        // Preserve the established terminal target policy.
                        nextOrigin.animatableData = sample(duration)
                    }
                case .move:
                    sample = { _ in frame.target.animatableData }
                    sampleVelocity = { _ in .zero }
                    speed = .zero
                }
                segments.append(Segment(start: time, end: time + duration, origin: origin,
                                        sample: sample, sampleVelocity: sampleVelocity))
            } else {
                speed = .zero
            }
            time += duration
            origin = nextOrigin
        }
        // The last value also covers a trailing MoveKeyframe or a zero-duration track.
        segments.append(Segment(start: time, end: .infinity, origin: origin,
                                sample: nil, sampleVelocity: nil))
        return segments
    }
}

private struct Segment<Value: Animatable> {
    let start: TimeInterval
    let end: TimeInterval
    let origin: Value
    let sample: ((TimeInterval) -> Value.AnimatableData)?
    let sampleVelocity: ((TimeInterval) -> Value.AnimatableData)?
}

private func activeSegment<T: Animatable>(_ segments: [Segment<T>], at time: TimeInterval) -> Segment<T> {
    var low = 0
    var high = segments.count - 1
    while low < high {
        let mid = low + (high - low) / 2
        if time < segments[mid].end { high = mid } else { low = mid + 1 }
    }
    return segments[low]
}

// A timeline can animate key paths on an arbitrary root value, not just
// an Animatable root. Keep actual animated-track velocities keyed by the
// exact paths; an unanimated property is not its own velocity.
struct KeyframeVelocitySnapshot {
    fileprivate let values: [AnyKeyPath: Any]
}

public struct _ResolvedKeyframes<Value> {
    fileprivate var duration: TimeInterval = 0
    fileprivate var tracks: [(inout Value, TimeInterval) -> Void] = []
    fileprivate var velocityTracks: [AnyKeyPath: (TimeInterval) -> Any] = [:]
    fileprivate var inheritedVelocity: KeyframeVelocitySnapshot?

    mutating func add<T: Animatable>(
        _ track: _ResolvedKeyframeTrackContent<T>, keyPath: WritableKeyPath<Value, T>,
        initialValue: Value, initialVelocity: Value?
    ) {
        let previous = inheritedVelocity?.values[keyPath] as? T ?? initialVelocity?[keyPath: keyPath]
        let segments = track.segments(from: initialValue[keyPath: keyPath], velocity: previous)
        duration = max(duration, segments.last!.start)
        tracks.append { value, time in
            let segment = activeSegment(segments, at: time)
            var result = segment.origin
            if let sample = segment.sample { result.animatableData = sample(time - segment.start) }
            value[keyPath: keyPath] = result
        }
        // Competing tracks for one exact path already render in order;
        // the final writer also supplies that path's velocity.
        velocityTracks[keyPath] = { time in
            let segment = activeSegment(segments, at: time)
            var result = segment.origin
            result.animatableData = segment.sampleVelocity?(time - segment.start) ?? .zero
            return result
        }
    }
}

public struct KeyframeTimeline<Value> {
    private let initial: Value
    private let resolved: _ResolvedKeyframes<Value>

    public init<K: Keyframes>(initialValue: Value, @KeyframesBuilder<Value> content: () -> K) where K.Value == Value {
        self.init(initialValue: initialValue, inheritedVelocity: nil, content: content)
    }

    init<K: Keyframes>(initialValue: Value, inheritedVelocity: KeyframeVelocitySnapshot?,
                       @KeyframesBuilder<Value> content: () -> K) where K.Value == Value {
        initial = initialValue
        var frames = _ResolvedKeyframes<Value>()
        frames.inheritedVelocity = inheritedVelocity
        content()._resolve(into: &frames, initialValue: initialValue, initialVelocity: nil)
        frames.inheritedVelocity = nil
        resolved = frames
    }

    func velocitySnapshot(time: Double) -> KeyframeVelocitySnapshot {
        let position = min(duration, max(0, time))
        return KeyframeVelocitySnapshot(values: resolved.velocityTracks.mapValues { $0(position) })
    }

    public var duration: TimeInterval { resolved.duration }

    public func value(time: Double) -> Value {
        var value = initial
        let position = min(duration, max(0, time))
        for track in resolved.tracks { track(&value, position) }
        return value
    }

    public func value(progress: Double) -> Value { value(time: progress * duration) }
}
