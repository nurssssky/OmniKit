import Combine
import Foundation

// Keep the clock and scheduler injectable so interruption and cancellation
// can be verified without a renderer or a device.
final class KeyframePlayback<Value>: ObservableObject {
    typealias Schedule = (@escaping () -> Void) -> () -> Void

    let objectWillChange = ObservableObjectPublisher()
    private(set) var value: Value
    private let now: () -> TimeInterval
    private let schedule: Schedule
    private var cancelTimer: (() -> Void)?
    private var generation: UInt = 0
    private var activeTimeline: KeyframeTimeline<Value>?
    private var displayedTime: TimeInterval = 0

    init(_ initial: Value,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         schedule: @escaping Schedule = KeyframePlayback.scheduleTimer) {
        value = initial
        self.now = now
        self.schedule = schedule
    }

    private static func scheduleTimer(_ tick: @escaping () -> Void) -> () -> Void {
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in tick() }
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }

    private func invalidate() -> UInt {
        generation &+= 1
        let token = generation
        let cancel = cancelTimer
        // A retired track can own arbitrary user values. Keep it alive until
        // the property write has ended, so their deinits can reenter safely.
        withExtendedLifetime(activeTimeline) {
            cancelTimer = nil
            displayedTime = 0
            activeTimeline = nil
        }
        cancel?()
        return token
    }

    func stop() { _ = invalidate() }

    func velocitySnapshot() -> KeyframeVelocitySnapshot? {
        activeTimeline?.velocitySnapshot(time: displayedTime)
    }

    // ObservableObject publication may synchronously trigger a replacement
    // animation. Check generation again after publishing the change and
    // before assigning state, so the old animation cannot overwrite it.
    private func publish(_ value: Value, timeline: KeyframeTimeline<Value>?, at time: TimeInterval,
                         generation token: UInt) {
        guard generation == token else { return }
        objectWillChange.send()
        guard generation == token else { return }
        // Assignment can release a user object's last reference. Complete
        // this entire snapshot before releasing it: starting/stopping playback
        // from its deinit must not overlap any of the property writes.
        withExtendedLifetime((self.value, activeTimeline)) {
            self.value = value
            activeTimeline = timeline
            displayedTime = time
        }
    }

    func play(_ timeline: KeyframeTimeline<Value>, repeating: Bool) {
        // Cancelling the old timer can release client captures or otherwise
        // synchronously stop or replace playback. That newer operation wins.
        let token = invalidate()
        guard generation == token else { return }
        let duration = timeline.duration
        let animated = duration.isFinite && duration > 0
        publish(timeline.value(time: 0), timeline: animated ? timeline : nil, at: 0, generation: token)
        guard generation == token, animated else { return }

        // Sample elapsed time rather than counting callbacks. A busy run
        // loop can drop frames without lengthening tracks or drifting cycles.
        let start = now()
        let cancel = schedule { [weak self] in
            guard let self, self.generation == token else { return }
            let elapsed = max(0, self.now() - start)
            let time = repeating ? elapsed.truncatingRemainder(dividingBy: duration) : min(elapsed, duration)
            self.publish(timeline.value(time: time), timeline: timeline, at: time, generation: token)
            if !repeating && elapsed >= duration && self.generation == token { self.stop() }
        }
        // Even a scheduler that invokes a callback before returning its
        // cancellation handle must not overwrite a newer animation's timer.
        if generation == token { cancelTimer = cancel } else { cancel() }
    }

    deinit { cancelTimer?() }
}
