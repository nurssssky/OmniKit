import SwiftUI

private func scaled<Vector: VectorArithmetic>(_ value: Vector, by factor: Double) -> Vector {
    var result = value
    result.scale(by: factor)
    return result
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
            return slope.isFinite ? scaled(next.target.animatableData - current.target.animatableData, by: slope) : .zero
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
            let delta = frame.target.animatableData - from
            let duration = frame.duration
            var nextOrigin = frame.target
            let sample: (TimeInterval) -> Vector
            if duration > 0 {
                switch frame.interpolation {
                case .linear(let curve):
                    sample = { from + scaled(delta, by: curve.value(at: $0 / duration)) }
                    let slope = curve.velocity(at: 1) / duration
                    speed = slope.isFinite ? scaled(delta, by: slope) : .zero
                case .cubic(let start, let end):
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
                    speed = v1
                case .spring(let spring, let start):
                    let velocity = start ?? speed
                    sample = { from + spring.value(target: delta, initialVelocity: velocity, time: $0) }
                    speed = spring.velocity(target: delta, initialVelocity: velocity, time: duration)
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
                    speed = .zero
                }
                segments.append(Segment(start: time, end: time + duration, origin: origin, sample: sample))
            } else {
                speed = .zero
            }
            time += duration
            origin = nextOrigin
        }
        // The last value also covers a trailing MoveKeyframe or a zero-duration track.
        segments.append(Segment(start: time, end: .infinity, origin: origin, sample: nil))
        return segments
    }
}

private struct Segment<Value: Animatable> {
    let start: TimeInterval
    let end: TimeInterval
    let origin: Value
    let sample: ((TimeInterval) -> Value.AnimatableData)?
}

public struct _ResolvedKeyframes<Value> {
    fileprivate var duration: TimeInterval = 0
    fileprivate var tracks: [(inout Value, TimeInterval) -> Void] = []

    mutating func add<T: Animatable>(
        _ track: _ResolvedKeyframeTrackContent<T>, keyPath: WritableKeyPath<Value, T>,
        initialValue: Value, initialVelocity: Value?
    ) {
        let segments = track.segments(from: initialValue[keyPath: keyPath], velocity: initialVelocity?[keyPath: keyPath])
        duration = max(duration, segments.last!.start)
        tracks.append { value, time in
            var low = 0
            var high = segments.count - 1
            while low < high {
                let mid = low + (high - low) / 2
                if time < segments[mid].end { high = mid } else { low = mid + 1 }
            }
            let segment = segments[low]
            var result = segment.origin
            if let sample = segment.sample { result.animatableData = sample(time - segment.start) }
            value[keyPath: keyPath] = result
        }
    }
}

public struct KeyframeTimeline<Value> {
    private let initial: Value
    private let resolved: _ResolvedKeyframes<Value>

    public init<K: Keyframes>(initialValue: Value, @KeyframesBuilder<Value> content: () -> K) where K.Value == Value {
        initial = initialValue
        var frames = _ResolvedKeyframes<Value>()
        content()._resolve(into: &frames, initialValue: initialValue, initialVelocity: nil)
        resolved = frames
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
