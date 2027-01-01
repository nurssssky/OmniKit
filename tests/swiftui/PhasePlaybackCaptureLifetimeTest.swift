import Foundation
import SwiftUI

private final class Recorder {
    var requests: [Int] = []
    var releases = 0
}

private final class Capture {
    let recorder: Recorder
    let onRelease: () -> Void
    init(_ recorder: Recorder, onRelease: @escaping () -> Void = {}) {
        self.recorder = recorder
        self.onRelease = onRelease
    }
    func record(_ next: Int) { recorder.requests.append(next) }
    deinit { recorder.releases += 1; onRelease() }
}

@main
struct PhasePlaybackCaptureLifetimeTest {
    static func wait(_ predicate: () -> Bool, timeout: TimeInterval = 2) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !predicate() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        }
        return predicate()
    }

    static func main() {
        // Real Dispatch main-queue jobs, not an injected fake queue. The
        // second phase's long deadline must not retain user closure captures
        // after cancellation, even though Dispatch can keep the work item.
        let delay: TimeInterval = 1.0
        var failures: [String] = []
        let stopped = PhasePlayback()
        let stopRecorder = Recorder()
        var capture: Capture? = Capture(stopRecorder)
        weak var weakCapture = capture
        stopped.play(count: 2, repeating: true) { [captured = capture!] next in
            precondition(Thread.isMainThread)
            captured.record(next)
            return .linear(duration: delay)
        }
        capture = nil
        precondition(wait { stopped.index == 1 })
        precondition(stopRecorder.requests == [1] && weakCapture != nil)
        stopped.stop()
        stopped.stop()  // Cancellation is idempotent.
        if weakCapture != nil || stopRecorder.releases != 1 {
            failures.append("stopped callback retained user capture")
        }

        let detachRecorder = Recorder()
        var detached: PhasePlayback? = PhasePlayback()
        weak var weakPlayback = detached
        var detachCapture: Capture? = Capture(detachRecorder)
        weak var weakDetachCapture = detachCapture
        detached?.play(count: 2, repeating: true) { [captured = detachCapture!] next in
            precondition(Thread.isMainThread)
            captured.record(next)
            return .linear(duration: delay)
        }
        detachCapture = nil
        precondition(wait { weakPlayback?.index == 1 })
        precondition(detachRecorder.requests == [1] && weakDetachCapture != nil)
        detached = nil
        precondition(weakPlayback == nil)
        if weakDetachCapture != nil || detachRecorder.releases != 1 {
            failures.append("detached callback retained user capture")
        }

        // The intended capture release occurs synchronously when cancelling
        // on main. A capture deinitializer is user code and can initiate a
        // newer replacement; stop, play and reset must not override it.
        for operation in ["stop", "play", "reset"] {
            let playback = PhasePlayback()
            let recorder = Recorder()
            var replacements: [Int] = []
            var outerRequests: [Int] = []
            var original: Capture? = Capture(recorder) { [weak playback] in
                playback?.play(count: 3, repeating: false) { next in
                    replacements.append(next)
                    return .linear(duration: delay)
                }
            }
            weak var weakOriginal = original
            playback.play(count: 3, repeating: true) { [captured = original!] next in
                captured.record(next)
                return .linear(duration: delay)
            }
            original = nil
            precondition(wait { playback.index == 1 })
            precondition(weakOriginal != nil && recorder.requests == [1])
            if operation == "stop" {
                playback.stop()
            } else if operation == "reset" {
                playback.reset()
            } else {
                playback.play(count: 3, repeating: true) { next in
                    outerRequests.append(next)
                    return .linear(duration: delay)
                }
            }
            if weakOriginal != nil {
                failures.append("reentrant capture release was delayed, operation=\(operation)")
                // Stop any outer work and prevent delayed continuations from
                // interfering with the next probe. The weak owner will vanish.
                playback.stop()
            } else {
                if !wait({ !replacements.isEmpty }, timeout: 0.4) || replacements.first != 2 || !outerRequests.isEmpty {
                    failures.append("capture deinit replacement lost ownership, operation=\(operation)")
                }
                playback.stop()
            }
        }

        // Wait beyond the original cancelled deadlines: no callback should
        // execute late, and release count stays exactly once. Baseline also
        // demonstrates delayed release rather than an indefinite leak.
        RunLoop.main.run(until: Date().addingTimeInterval(delay + 0.1))
        precondition(stopped.index == 1 && stopRecorder.requests == [1])
        precondition(detachRecorder.requests == [1])
        precondition(weakCapture == nil && weakDetachCapture == nil)
        precondition(stopRecorder.releases == 1 && detachRecorder.releases == 1)
        if !failures.isEmpty {
            for failure in failures { print("PHASE_CAPTURE_LIFETIME_FAIL: \(failure)") }
            print("PHASE_CAPTURE_LIFETIME_FAILURE_POSTCHECK releasedOnce=true lateCallbacks=false")
            exit(1)
        }
        print("PHASE_CAPTURE_LIFETIME_PASS stop=released detach=released deinitReentry=stop,play,reset-newest mainQueue=true idempotent=true lateCallbacks=false")
    }
}
