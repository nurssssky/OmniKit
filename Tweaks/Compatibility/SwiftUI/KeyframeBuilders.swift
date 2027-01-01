import SwiftUI

// Builders preserve the order of segments within a track. Separate tracks
// write independent key paths on the same timeline.
private struct TrackSequence<Value: Animatable>: KeyframeTrackContent {
    typealias Body = Self
    let resolve: (inout _ResolvedKeyframeTrackContent<Value>) -> Void

    func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolve(&resolved)
    }
}

private struct ParallelTracks<Value>: Keyframes {
    typealias Body = Never
    let resolve: (inout _ResolvedKeyframes<Value>, Value, Value?) -> Void

    func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {
        resolve(&resolved, initialValue, initialVelocity)
    }
}

@resultBuilder
public struct KeyframeTrackContentBuilder<Value: Animatable> {
    public struct Conditional<ConditionalValue, First: KeyframeTrackContent, Second: KeyframeTrackContent>: KeyframeTrackContent
        where ConditionalValue == First.Value, First.Value == Second.Value {
        public typealias Body = Self
        public typealias Value = ConditionalValue
        fileprivate let resolve: (inout _ResolvedKeyframeTrackContent<Value>) -> Void

        public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
            resolve(&resolved)
        }
    }

    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where K.Value == Value {
        expression
    }

    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where K.Value == Value {
        first
    }

    public static func buildPartialBlock<K0: KeyframeTrackContent, K1: KeyframeTrackContent>(
        accumulated: K0, next: K1
    ) -> some KeyframeTrackContent<Value> where K0.Value == Value, K1.Value == Value {
        TrackSequence<Value> { resolved in
            accumulated._resolve(into: &resolved)
            next._resolve(into: &resolved)
        }
    }

    public static func buildArray<K: KeyframeTrackContent>(_ components: [K]) -> some KeyframeTrackContent<Value>
        where K.Value == Value {
        TrackSequence<Value> { resolved in
            for component in components { component._resolve(into: &resolved) }
        }
    }

    public static func buildBlock() -> some KeyframeTrackContent<Value> { TrackSequence<Value> { _ in } }

    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(
        first component: First
    ) -> Conditional<Value, First, Second> where First.Value == Value, Second.Value == Value {
        Conditional(resolve: component._resolve)
    }

    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(
        second component: Second
    ) -> Conditional<Value, First, Second> where First.Value == Value, Second.Value == Value {
        Conditional(resolve: component._resolve)
    }
}

@resultBuilder
public struct KeyframesBuilder<Value> {
    public static func buildExpression<K: Keyframes>(_ expression: K) -> K where K.Value == Value {
        expression
    }

    public static func buildPartialBlock<K: Keyframes>(first: K) -> K where K.Value == Value {
        first
    }

    public static func buildPartialBlock<K0: Keyframes, K1: Keyframes>(
        accumulated: K0, next: K1
    ) -> some Keyframes<Value> where K0.Value == Value, K1.Value == Value {
        ParallelTracks<Value> { resolved, initial, velocity in
            accumulated._resolve(into: &resolved, initialValue: initial, initialVelocity: velocity)
            next._resolve(into: &resolved, initialValue: initial, initialVelocity: velocity)
        }
    }

    public static func buildBlock() -> some Keyframes<Value> { ParallelTracks<Value> { _, _, _ in } }

    public static func buildFinalResult<K: Keyframes>(_ component: K) -> K where K.Value == Value {
        component
    }

    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where K.Value == Value {
        expression
    }

    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where K.Value == Value {
        first
    }

    public static func buildPartialBlock<K0: KeyframeTrackContent, K1: KeyframeTrackContent>(
        accumulated: K0, next: K1
    ) -> some KeyframeTrackContent<Value> where K0.Value == Value, K1.Value == Value {
        KeyframeTrackContentBuilder<Value>.buildPartialBlock(accumulated: accumulated, next: next)
    }

    public static func buildArray<K: KeyframeTrackContent>(_ components: [K]) -> some KeyframeTrackContent<Value>
        where K.Value == Value {
        KeyframeTrackContentBuilder<Value>.buildArray(components)
    }

    public static func buildBlock() -> some KeyframeTrackContent<Value> where Value: Animatable {
        KeyframeTrackContentBuilder<Value>.buildBlock()
    }

    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(
        first component: First
    ) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
        where First.Value == Value, Second.Value == Value {
        KeyframeTrackContentBuilder<Value>.buildEither(first: component)
    }

    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(
        second component: Second
    ) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
        where First.Value == Value, Second.Value == Value {
        KeyframeTrackContentBuilder<Value>.buildEither(second: component)
    }

    public static func buildFinalResult<K: KeyframeTrackContent>(_ component: K) -> KeyframeTrack<Value, Value, K>
        where K.Value == Value {
        KeyframeTrack { component }
    }
}
