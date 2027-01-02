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
            return explicit ?? scaled(next.target.animatableData - start, by: 1 / (current.duration + next.duration))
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
                    let delta = frame.target.animatableData - from
                    let v0 = start ?? speed
                    let v1 = end ?? tangent(after: index, from: from)
                    // Cubic Hermite tangents are velocities in units per second.
                    sample = { elapsed in
                        let t = elapsed / duration
                        let position = scaled(delta, by: t * t * (3 - 2 * t))
                        let incoming = scaled(v0, by: duration * t * (1 - t) * (1 - t))
                        let outgoing = scaled(v1, by: duration * t * t * (t - 1))
                        return from + position + incoming + outgoing
                    }
                    sampleVelocity = { elapsed in
                        let t = elapsed / duration
                        let position = scaled(delta, by: 6 * t * (1 - t) / duration)
                        let incoming = scaled(v0, by: 1 - 4 * t + 3 * t * t)
                        let outgoing = scaled(v1, by: 3 * t * t - 2 * t)
                        return position + incoming + outgoing
                    }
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
