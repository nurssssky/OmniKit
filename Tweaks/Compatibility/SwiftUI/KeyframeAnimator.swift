import Combine
import SwiftUI

private struct KeyframeRenderer<Value, KeyframePath: Keyframes, Content: View>: View where KeyframePath.Value == Value {
    private let initial: Value
    private let trigger: AnimationTrigger?
    private let repeating: Bool
    private let content: (Value) -> Content
    private let keyframes: (Value) -> KeyframePath
    @StateObject private var playback: KeyframePlayback<Value>

    init(initialValue: Value, trigger: AnimationTrigger? = nil, repeating: Bool = false,
         content: @escaping (Value) -> Content, keyframes: @escaping (Value) -> KeyframePath) {
        self.initial = initialValue
        self.trigger = trigger
        self.repeating = repeating
        self.content = content
        self.keyframes = keyframes
        _playback = StateObject(wrappedValue: KeyframePlayback(initialValue))
    }

    var body: some View {
        content(playback.value)
            .onAppear {
                if trigger == nil { start(at: initial) }
            }
            // The one-argument SwiftUI 16 onChange can retain the previous
            // keyframes closure. Build the new timeline with this render's inputs.
            .modifier(TwoValueOnChange(value: trigger, initial: false) { _, _ in
                start(at: playback.value, inheritedVelocity: playback.velocitySnapshot())
            })
            .modifier(TwoValueOnChange(value: repeating, initial: false) { _, _ in
                if trigger == nil { start(at: initial) }
            })
            .onDisappear { playback.stop() }
    }

    @MainActor
    private func start(at value: Value, inheritedVelocity: KeyframeVelocitySnapshot? = nil) {
        let timeline = KeyframeTimeline(initialValue: value, inheritedVelocity: inheritedVelocity) { keyframes(value) }
        playback.play(timeline, repeating: repeating)
    }
}

public struct KeyframeAnimator<Value, KeyframePath: Keyframes, Content: View>: View where KeyframePath.Value == Value {
    public typealias Body = Never
    private let renderer: KeyframeRenderer<Value, KeyframePath, Content>

    public init<Trigger: Equatable>(
        initialValue: Value, trigger: Trigger,
        @ViewBuilder content: @escaping (Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath
    ) {
        renderer = KeyframeRenderer(initialValue: initialValue, trigger: AnimationTrigger(trigger), content: content, keyframes: keyframes)
    }

    public init(
        initialValue: Value, repeating: Bool = true,
        @ViewBuilder content: @escaping (Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath
    ) {
        renderer = KeyframeRenderer(initialValue: initialValue, repeating: repeating, content: content, keyframes: keyframes)
    }

    public var body: Never { return preconditionFailure("Primitive keyframe animators have no body") }

    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        KeyframeRenderer._makeView(view: view[\.renderer], inputs: inputs)
    }

    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        KeyframeRenderer._makeViewList(view: view[\.renderer], inputs: inputs)
    }

    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

public extension View {
    func keyframeAnimator<Value, Trigger: Equatable, Content: View, Tracks: Keyframes>(
        initialValue: Value, trigger: Trigger,
        @ViewBuilder content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> Tracks
    ) -> some View where Tracks.Value == Value {
        KeyframeAnimator(initialValue: initialValue, trigger: trigger, content: {
            content(PlaceholderContentView(self), $0)
        }, keyframes: keyframes)
    }

    func keyframeAnimator<Value, Content: View, Tracks: Keyframes>(
        initialValue: Value, repeating: Bool = true,
        @ViewBuilder content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> Tracks
    ) -> some View where Tracks.Value == Value {
        KeyframeAnimator(initialValue: initialValue, repeating: repeating, content: {
            content(PlaceholderContentView(self), $0)
        }, keyframes: keyframes)
    }
}
