import Foundation
import SwiftUI

// Run the actual production Dispatch work item (or the mechanically extracted
// unchanged original class), against a deterministic, owner-triggered stop
// or replacement. No platform frame/timing parity is asserted.
@main
struct PhasePlaybackReentrancyProbe {
    static func wait(_ predicate: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(2)
        while !predicate(), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        }
        return predicate()
    }

    static func main() {
        var failures: [String] = []
        let stopped = PhasePlayback()
        var stopRequests: [Int] = []
        stopped.play(count: 3, repeating: true) { [weak stopped] next in
            stopRequests.append(next)
            stopped?.stop()
            return nil
        }
        if !wait({ !stopRequests.isEmpty }) { failures.append("stop callback never ran") }
        if stopped.index != 0 { failures.append("stale work mutated stopped index to \(stopped.index)") }
        stopped.stop()

        let replaced = PhasePlayback()
        var oldRequests: [Int] = []
        var replacementRequests: [Int] = []
        replaced.play(count: 3, repeating: true) { [weak replaced] next in
            oldRequests.append(next)
            if oldRequests.count == 1 {
                replaced?.play(count: 2, repeating: false) { next in
                    replacementRequests.append(next)
                    return nil
                }
            }
            return nil
        }
        if !wait({ !replacementRequests.isEmpty }) { failures.append("replacement callback never ran") }
        if replacementRequests.first != 1 {
            failures.append("stale work changed replacement's first requested phase to \(replacementRequests)")
        }
        replaced.stop()
        if failures.isEmpty {
            print("PHASE_PLAYBACK_REAL_QUEUE_REENTRY_PASS stop=unchanged replacement=first")
        } else {
            for failure in failures { print("PHASE_PLAYBACK_BASELINE_DEFECT: \(failure)") }
            exit(1)
        }
    }
}
