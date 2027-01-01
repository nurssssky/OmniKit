import Foundation
import Combine
import SwiftUI

private final class PlaybackReleaseToken {
    var onRelease: (() -> Void)?
    deinit { onRelease?() }
}

private struct PlaybackLeaseValue: Animatable {
    var position: Double
    var token: PlaybackReleaseToken?
    var animatableData: Double {
        get { position }
        set { position = newValue }
    }
}

@main
struct KeyframePlaybackLifecycleTest {
    // The value of an unanimated field can own an object. Losing its last
    // reference synchronously starts another playback, without any publisher
    // observer or timer cancellation. The replacement owns all three published
    // fields (value, active timeline and displayed time).
    private static func checkOutgoingValueRelease() {
        var clock: Double = 0
        var jobs: [() -> Void] = []
        var cancellations: [Int] = []
        var releases = 0
        var seed: PlaybackLeaseValue? = .init(position: -1, token: PlaybackReleaseToken())
        weak var token = seed?.token
        let player = KeyframePlayback(seed!, now: { clock }, schedule: { callback in
            let id = jobs.count
            jobs.append(callback)
            return { cancellations.append(id) }
        })
        seed = nil
        let newer = KeyframeTimeline(initialValue: PlaybackLeaseValue(position: 100, token: nil)) {
            KeyframeTrack(\.position) { LinearKeyframe(140, duration: 1) }
        }
        let older = KeyframeTimeline(initialValue: PlaybackLeaseValue(position: 20, token: nil)) {
            KeyframeTrack(\.position) { LinearKeyframe(30, duration: 1) }
        }
        token!.onRelease = { [weak player] in
            releases += 1
            player?.play(newer, repeating: false)
        }
        player.play(older, repeating: false)
        precondition(releases == 1 && token == nil && player.value.position == 100)
        precondition(jobs.count == 1 && cancellations.isEmpty)
        let next = KeyframeTimeline(initialValue: player.value, inheritedVelocity: player.velocitySnapshot()) {
            KeyframeTrack(\.position) { CubicKeyframe(180, duration: 1) }
        }
        let slope = (next.value(time: 1e-6).position - next.value(time: 0).position) * 1e6
        precondition(abs(slope - 40) < 0.001)
        clock = 0.1
        jobs[0]()
        precondition(abs(player.value.position - 104) < 1e-10)
        player.stop()
        precondition(cancellations == [0] && player.velocitySnapshot() == nil)
    }

    // An active timeline can outlive its scheduled tick. Its unsampled last
    // frame owns a token which is released when stop() clears the timeline.
    private static func checkRetiredTimelineRelease() {
        var clock: Double = 0
        var tick: (() -> Void)?
        var releases = 0
        var jobs = 0
        var cancellations: [Int] = []
        let player = KeyframePlayback(PlaybackLeaseValue(position: 0, token: nil),
                                      now: { clock }, schedule: { callback in
            let id = jobs
            jobs += 1
            tick = callback
            return { cancellations.append(id) }
        })
        let newer = KeyframeTimeline(initialValue: PlaybackLeaseValue(position: 100, token: nil)) {
            LinearKeyframe(PlaybackLeaseValue(position: 140, token: nil), duration: 1)
        }
        weak var observed: PlaybackReleaseToken?
        do {
            let resource = PlaybackReleaseToken()
            observed = resource
            player.play(KeyframeTimeline(initialValue: PlaybackLeaseValue(position: 0, token: nil)) {
                LinearKeyframe(PlaybackLeaseValue(position: 10, token: resource), duration: 1)
            }, repeating: false)
        }
        tick = nil
        observed!.onRelease = { [weak player] in
            releases += 1
            player?.play(newer, repeating: false)
        }
        player.stop()
        precondition(releases == 1 && observed == nil && player.value.position == 100)
        precondition(jobs == 2 && cancellations == [0])
        clock = 0.1
        tick?()
        precondition(abs(player.value.position - 104) < 1e-10)
        player.stop()
        precondition(cancellations == [0, 1] && player.velocitySnapshot() == nil)
    }

    static func main() {
        var clock: TimeInterval = 0
        var callbacks: [() -> Void] = []
        var cancellations: [Int] = []
        let playback = KeyframePlayback<Double>(0, now: { clock }, schedule: { callback in
            let id = callbacks.count
            callbacks.append(callback)
            return { cancellations.append(id) }
        })
        let first = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(10.0, duration: 1)
        }
        playback.play(first, repeating: false)
        clock = 0.4
        callbacks[0]()
        precondition(playback.value == 4)

        let replacement = KeyframeTimeline(initialValue: playback.value,
                                           inheritedVelocity: playback.velocitySnapshot()) {
            CubicKeyframe(20.0, duration: 1)
        }
        playback.play(replacement, repeating: false)
        precondition(cancellations == [0] && playback.value == 4)
        clock = 0.41
        callbacks[0]() // Old timer must not publish into a newer animation.
        precondition(playback.value == 4)
        callbacks[1]()
        precondition(abs(playback.value - replacement.value(time: 0.01)) < 1e-10)
        playback.stop()
        let stopped = playback.value
        clock = 0.6
        callbacks[1]()
        precondition(playback.value == stopped && playback.velocitySnapshot() == nil)
        precondition(cancellations == [0, 1])

        // Repeating elapsed-time sampling retains the active track motion.
        playback.play(first, repeating: true)
        clock = 1.8
        callbacks[2]()
        precondition(abs(playback.value - 2) < 1e-10)
        let loopReplacement = KeyframeTimeline(initialValue: playback.value,
                                               inheritedVelocity: playback.velocitySnapshot()) {
            CubicKeyframe(5.0, duration: 1)
        }
        let derivative = (loopReplacement.value(time: 1e-6) - loopReplacement.value(time: 0)) / 1e-6
        precondition(abs(derivative - 10) < 1e-3)

        playback.stop()
        let move = KeyframeTimeline(initialValue: 0.0) { MoveKeyframe(7.0) }
        let previousCount = callbacks.count
        playback.play(move, repeating: false)
        precondition(playback.value == 7 && playback.velocitySnapshot() == nil && callbacks.count == previousCount)

        // Reenter on synchronous objectWillChange at the old animation's
        // terminal tick. The replacement must retain both value and timer.
        let reentrant = KeyframeTimeline(initialValue: 7.0) {
            LinearKeyframe(9.0, duration: 0.5)
        }
        var replace = false
        let observer = playback.objectWillChange.sink { _ in
            if replace {
                replace = false
                playback.play(reentrant, repeating: false)
            }
        }
        defer { observer.cancel() }

        playback.play(first, repeating: false)
        let oldIndex = callbacks.count - 1
        clock += 1.1
        replace = true
        callbacks[oldIndex]()
        let newIndex = callbacks.count - 1
        precondition(newIndex > oldIndex && cancellations.contains(oldIndex))
        precondition(!cancellations.contains(newIndex), "old terminal tick must not stop reentrant replacement")
        precondition(playback.value == 7, "old terminal tick must not overwrite reentrant replacement")
        clock += 0.25
        callbacks[newIndex]()
        precondition(abs(playback.value - 8) < 1e-10)
        clock += 0.3
        callbacks[newIndex]()
        precondition(playback.value == 9 && playback.velocitySnapshot() == nil)

        // Reentry during initial publication must not schedule an old
        // animation after the replacement has been installed.
        let before = callbacks.count
        replace = true
        playback.play(first, repeating: false)
        precondition(callbacks.count == before + 1 && playback.value == 7)
        playback.stop()
        // Reentry can also happen while the previous timer is being
        // cancelled, before the next timeline publishes its initial value.
        for startNested in [true, false] {
            var time: TimeInterval = 0
            var jobs: [() -> Void] = []
            var cancelled: [Int] = []
            var onCancel: (() -> Void)?
            let subject = KeyframePlayback<Double>(0, now: { time }, schedule: { callback in
                let id = jobs.count
                jobs.append(callback)
                return {
                    cancelled.append(id)
                    let action = onCancel
                    onCancel = nil
                    action?()
                }
            })
            subject.play(first, repeating: false)
            onCancel = {
                if startNested { subject.play(reentrant, repeating: false) }
                else { subject.stop() }
            }
            subject.play(replacement, repeating: false)
            precondition(cancelled == [0])
            jobs[0]() // Stale first timer cannot publish.
            if startNested {
                precondition(jobs.count == 2 && subject.value == 7)
                time = 0.25
                jobs[1]()
                precondition(abs(subject.value - 8) < 1e-10)
                subject.stop()
                precondition(cancelled == [0, 1])
            } else {
                precondition(jobs.count == 1 && subject.value == 0)
                precondition(subject.velocitySnapshot() == nil)
            }
        }
        checkOutgoingValueRelease()
        checkRetiredTimelineRelease()
        print("KEYFRAME_PLAYBACK_LIFECYCLE_PASS stale=ignored repeat=sampled stop=cleared move=instant reentrant=protected cancel_reentry=play,stop release_reentry=value,timeline")
    }
}
