import Combine
import SwiftUI

private struct PhaseSequence<Phase: Equatable>: Equatable {
    let phases: [Phase]
    let trigger: AnimationTrigger?
}

private final class PhasePlayback: ObservableObject {
    @Published private(set) var index = 0
    private var pending: DispatchWorkItem?

    func stop() {
        pending?.cancel()
        pending = nil
    }

    func reset() {
        stop()
        if index != 0 { index = 0 }
    }

    func play(count: Int, repeating: Bool, animation: @escaping (Int) -> Animation?) {
        stop()
        guard count > 1 else { return }
        advance(after: 0, count: count, repeating: repeating, animation: animation)
    }

    private func advance(after delay: TimeInterval, count: Int, repeating: Bool,
                         animation: @escaping (Int) -> Animation?) {
        guard delay.isFinite else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pending = nil
            let next = (self.index + 1) % count
            let transition = animation(next)
            withAnimation(transition) { self.index = next }
            // A triggered sequence returns to its first phase and rests.
            guard repeating || next != 0 else { return }
            // Keep nil or zero-duration phases observable and avoid a busy loop.
            let delay = max(1.0 / 60, transition?.estimatedDuration() ?? 0)
            self.advance(after: delay, count: count, repeating: repeating, animation: animation)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    deinit { pending?.cancel() }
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
