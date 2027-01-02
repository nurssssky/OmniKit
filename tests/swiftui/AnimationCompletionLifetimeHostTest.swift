import Dispatch
import Foundation
import SwiftUI

// Only the legacy API surface is represented here. The completion overload,
// error propagation, captured-object lifetime, and Dispatch.main are real.
// A nil animation makes this independent of renderer timing and Mirror data.
public extension Animation {
    static var `default`: Animation { timingCurve(0, 0, 1, 1, duration: 0) }
}

extension Animation {
    func estimatedDuration(_ criteria: AnimationCompletionCriteria) -> Double {
        fatalError("nil animation should not need an estimate")
    }
}

public struct Transaction {
    var animation: Animation?
    var disablesAnimations = false
}

func withAnimation<Result>(_ animation: Animation?, _ body: () throws -> Result) rethrows -> Result {
    try body()
}

@main
struct AnimationCompletionLifetimeHostTest {
    final class Marker {}
    final class BodyFailure: Error {}

    static func main() {
        let expected = BodyFailure()
        var bodyChanges = 0
        var events: [String] = []
        var failures: [String] = []
        weak var held: Marker?
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append(label) }
        }

        // Test a transaction which changes state and subsequently throws.
        // No callback should be lost on the error edge, nor called in body.
        do {
            let capture = Marker()
            held = capture
            let _: Int = try withAnimation(nil, completionCriteria: .removed) {
                bodyChanges += 1
                throw expected
            } completion: { [capture] in
                check(held === capture, "throwing callback capture")
                events.append("threw")
                withAnimation(nil) {
                    bodyChanges += 1
                } completion: {
                    events.append("nested")
                }
            }
            failures.append("did not rethrow")
        } catch {
            check((error as? BodyFailure) === expected, "rethrow original error")
        }

        check(held != nil, "throwing callback retained until delivery")
        check(bodyChanges == 1 && events.isEmpty, "body finished before callbacks")
        let answer = withAnimation(nil) { 42 } completion: { events.append("returned") }
        check(answer == 42 && events.isEmpty, "normal result and asynchronous delivery")

        // FIFO barriers also bound the test when a broken implementation
        // never delivers a completion. No sleeps, timing tolerances, or polling.
        DispatchQueue.main.async {
            check(events == ["threw", "returned"], "first delivery: \(events)")
            DispatchQueue.main.async {
                check(events == ["threw", "returned", "nested"], "reentrant delivery: \(events)")
                check(bodyChanges == 2, "reentrant body called exactly once")
                check(held == nil, "capture released after delivery")
                if failures.isEmpty {
                    print("ANIMATION_COMPLETION_LIFETIME_PASS throws=true rethrows_identity=true reentrant=true native_renderer=not-tested")
                    exit(0)
                }
                for failure in failures { print("FAIL: \(failure)") }
                exit(1)
            }
        }
        dispatchMain()
    }
}
