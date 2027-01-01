import Combine
import SwiftUI

private struct PhaseSequence<Phase: Equatable>: Equatable {
    let phases: [Phase]
    let trigger: AnimationTrigger?
}

public struct PhaseAnimator<Phase: Equatable, Content: View>: View {
    private let sequence: PhaseSequence<Phase>
    private let content: (Phase) -> Content
    private let animation: (Phase) -> Animation?
    @StateObject private var playback = PhasePlayback()

    public init<Phases: Sequence, Trigger: Equatable>(
        _ phases: Phases, trigger: Trigger,
        @ViewBuilder content: @escaping (Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) where Phases.Element == Phase {
        sequence = PhaseSequence(phases: Array(phases), trigger: AnimationTrigger(trigger))
        self.content = content
        self.animation = animation
    }

    public init<Phases: Sequence>(
        _ phases: Phases,
        @ViewBuilder content: @escaping (Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) where Phases.Element == Phase {
        sequence = PhaseSequence(phases: Array(phases), trigger: nil)
        self.content = content
        self.animation = animation
    }

    public var body: some View {
        Group {
            if !sequence.phases.isEmpty {
                content(sequence.phases[playback.index < sequence.phases.count ? playback.index : 0])
            }
        }
        .onAppear {
            if sequence.trigger == nil { play() }
        }
        .modifier(TwoValueOnChange(value: sequence, initial: false) { previous, current in
            if previous.phases != current.phases { playback.reset() }
            if current.trigger == nil || previous.trigger != current.trigger { play() }
        })
        .onDisappear { playback.stop() }
    }

    @MainActor
    private func play() {
        let phases = sequence.phases
        let transition = animation
        playback.play(count: phases.count, repeating: sequence.trigger == nil) { transition(phases[$0]) }
    }
}

public extension View {
    func phaseAnimator<Phase: Equatable, Phases: Sequence, Trigger: Equatable, Content: View>(
        _ phases: Phases, trigger: Trigger,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) -> some View where Phases.Element == Phase {
        PhaseAnimator(phases, trigger: trigger, content: {
            content(PlaceholderContentView(self), $0)
        }, animation: animation)
    }

    func phaseAnimator<Phase: Equatable, Phases: Sequence, Content: View>(
        _ phases: Phases,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) -> some View where Phases.Element == Phase {
        PhaseAnimator(phases, content: {
            content(PlaceholderContentView(self), $0)
        }, animation: animation)
    }
}
