import Foundation
import SwiftUI
import UIKit

private struct InterruptionValue {
    var horizontal: Double = 0
    var vertical: Double = 100
    var untouched = "constant"
}

private struct InterruptionSample {
    let trigger: Int
    let value: InterruptionValue
    let time: TimeInterval
}

private struct InterruptionBuild {
    let trigger: Int
    let value: InterruptionValue
    let time: TimeInterval
    let firstSampleIndex: Int
}

private final class InterruptionLog: @unchecked Sendable {
    var samples: [InterruptionSample] = []
    var builds: [InterruptionBuild] = []
    var appearances = 0
}

private enum InterruptionCase: String, CaseIterable {
    case cubic, spring, explicit, settled

    var inheritsMotion: Bool { self == .cubic || self == .spring }
}

extension SwiftUIClient {
    // Actual public hosted animator regression; never infer UIKit runtime
    // behavior from a source-linked build or the pure timeline derivative test.
    @MainActor
    static func verifyKeyframeInterruption(mode: String = "all") {
        let cases: [InterruptionCase]
        if mode == "all" {
            cases = InterruptionCase.allCases
        } else if let selected = InterruptionCase(rawValue: mode) {
            cases = [selected]
        } else {
            preconditionFailure("Use all, cubic, spring, explicit or settled")
        }

        for scenario in cases {
            verifyInterruption(scenario)
        }
        if mode == "all" {
            print("SWIFTUI_KEYFRAME_INTERRUPTION_PUBLIC_PASS cubic=momentum spring=momentum explicit=override terminal=rest tracks=independent")
        }
    }

    @MainActor
    private static func verifyInterruption(_ scenario: InterruptionCase) {
        let log = InterruptionLog()
        // 1.5s linear tracks start with exactly +120 and -80 units/s.
        // On interruption, both new destinations oppose those velocities.
        // The new implicit cubic/critical-spring paths have a broad positive
        // motion interval; a zero-velocity restart cannot pass the overshoot.
        let priorDuration = 1.5
        let priorHorizontal = 180.0
        let priorVertical = -20.0
        let replacementDuration = 1.0
        let spring = Spring(mass: 1, stiffness: 9, damping: 6)

        func fixture(trigger: Int) -> some View {
            Color.purple.frame(width: 20, height: 7)
                .onAppear { log.appearances += 1 }
                .keyframeAnimator(initialValue: InterruptionValue(), trigger: trigger) { view, value in
                    let _ = log.samples.append(InterruptionSample(
                        trigger: trigger, value: value, time: ProcessInfo.processInfo.systemUptime))
                    view.frame(width: 20 + abs(CGFloat(value.horizontal)) / 10,
                               height: 8 + abs(CGFloat(value.vertical)) / 10)
                } keyframes: { current in
                    let _ = log.builds.append(InterruptionBuild(
                        trigger: trigger, value: current, time: ProcessInfo.processInfo.systemUptime,
                        firstSampleIndex: log.samples.count))
                    KeyframeTrack(\.horizontal) {
                        if trigger == 1 {
                            LinearKeyframe(priorHorizontal, duration: priorDuration)
                        } else if scenario == .spring {
                            SpringKeyframe(current.horizontal - 20, duration: replacementDuration, spring: spring)
                        } else if scenario == .explicit {
                            CubicKeyframe(current.horizontal - 20, duration: replacementDuration,
                                          startVelocity: -50, endVelocity: 0)
                        } else {
                            CubicKeyframe(current.horizontal - 20, duration: replacementDuration, endVelocity: 0)
                        }
                    }
                    KeyframeTrack(\.vertical) {
                        if trigger == 1 {
                            LinearKeyframe(priorVertical, duration: priorDuration)
                        } else if scenario == .spring {
                            SpringKeyframe(current.vertical + 12, duration: replacementDuration, spring: spring)
                        } else if scenario == .explicit {
                            CubicKeyframe(current.vertical + 12, duration: replacementDuration,
                                          startVelocity: 30, endVelocity: 0)
                        } else {
                            CubicKeyframe(current.vertical + 12, duration: replacementDuration, endVelocity: 0)
                        }
                    }
                }
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 100))
        let host = UIHostingController(rootView: fixture(trigger: 0))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        defer { host.view.removeFromSuperview() }

        func update(_ trigger: Int) {
            host.rootView = fixture(trigger: trigger)
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
        }
        func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-6 }
        func at(_ sample: InterruptionSample?, trigger: Int, x: Double, y: Double) -> Bool {
            guard let sample, sample.trigger == trigger else { return false }
            return close(sample.value.horizontal, x) && close(sample.value.vertical, y)
        }

        host.view.layoutIfNeeded()
        runFrames(for: 2) {
            log.appearances == 1 && at(log.samples.last, trigger: 0, x: 0, y: 100)
        }
        precondition(log.appearances == 1 && log.builds.isEmpty &&
                     at(log.samples.last, trigger: 0, x: 0, y: 100),
                     "[\(scenario.rawValue)] initial presentation/build state")

        update(1)
        runFrames(for: 2) { !log.builds.isEmpty }
        precondition(log.builds.count == 1 && log.builds[0].trigger == 1
                     && close(log.builds[0].value.horizontal, 0)
                     && close(log.builds[0].value.vertical, 100),
                     "[\(scenario.rawValue)] prior timeline did not start at initial state")

        if scenario == .settled {
            runFrames(for: 3) {
                at(log.samples.last, trigger: 1, x: priorHorizontal, y: priorVertical)
            }
            precondition(at(log.samples.last, trigger: 1, x: priorHorizontal, y: priorVertical),
                         "[settled] prior timeline did not reach target")
            // Give the terminal timer/state a chance to finish before retarget.
            runFrames(for: 0.1)
        } else {
            func inWindow() -> Bool {
                guard let last = log.samples.last, last.trigger == 1 else { return false }
                return last.value.horizontal >= 30 && last.value.horizontal <= 120
            }
            runFrames(for: 3, until: inWindow)
            precondition(inWindow(),
                         "[\(scenario.rawValue)] inconclusive: no rendered prior sample in interruption window")
        }

        update(2)
        runFrames(for: 2) { log.builds.count >= 2 }
        precondition(log.builds.count == 2 && log.builds[1].trigger == 2,
                     "[\(scenario.rawValue)] replacement trigger did not build exactly once")
        let start = log.builds[1]
        let x0 = start.value.horizontal, y0 = start.value.vertical
        if scenario == .settled {
            precondition(close(x0, priorHorizontal) && close(y0, priorVertical),
                         "[settled] replacement did not start at prior target")
        } else {
            precondition(x0 > 15 && x0 < 165,
                         "[\(scenario.rawValue)] inconclusive: replacement missed active prior timeline")
            // Two tracks must reflect the same prior timeline instant.
            precondition(close(y0, 100 - (2.0 / 3) * x0),
                         "[\(scenario.rawValue)] replacement starts from inconsistent prior tracks")
        }

        let x1 = x0 - 20, y1 = y0 + 12
        runFrames(for: 3) { at(log.samples.last, trigger: 2, x: x1, y: y1) }
        precondition(at(log.samples.last, trigger: 2, x: x1, y: y1),
                     "[\(scenario.rawValue)] replacement missed exact terminal targets")

        // Content may render on the new root before its onChange builds the
        // timeline. Exclude every such sample by recording the build index.
        let rendered = log.samples.dropFirst(start.firstSampleIndex).filter {
            $0.trigger == 2 && $0.time >= start.time
        }
        precondition(rendered.count >= 4 &&
                     rendered.contains { close($0.value.horizontal, x1) && close($0.value.vertical, y1) },
                     "[\(scenario.rawValue)] inconclusive: replacement render samples missing")
        precondition(log.samples.allSatisfy {
            $0.value.horizontal.isFinite && $0.value.vertical.isFinite && $0.value.untouched == "constant"
        }, "[\(scenario.rawValue)] nonfinite presentation or untouched state changed")

        let early = rendered.filter { $0.time - start.time <= 0.45 }
        precondition(Set(early.map { $0.value.horizontal }).count >= 3,
                     "[\(scenario.rawValue)] inconclusive: insufficient distinct early rendered samples")
        if scenario.inheritsMotion {
            // Require both independently inherited velocities in the SAME
            // rendered sample, beyond numerical/frame jitter and toward the
            // old direction even though both new destinations lie opposite.
            precondition(early.contains { $0.value.horizontal > x0 + 3 && $0.value.vertical < y0 - 2 },
                         "[\(scenario.rawValue)] interruption lost prior velocity (no two-track momentum)")
        } else {
            // Explicit override and already-completed motion must start
            // toward the new destinations; old direction overshoot is wrong.
            precondition(rendered.allSatisfy {
                $0.value.horizontal <= x0 + 0.25 && $0.value.vertical >= y0 - 0.25
            }, "[\(scenario.rawValue)] stale momentum after explicit or finished predecessor")
            precondition(early.contains { $0.value.horizontal < x0 - 0.5 && $0.value.vertical > y0 + 0.3 },
                         "[\(scenario.rawValue)] inconclusive: no visible progress toward replacement targets")
        }

        update(2)
        runFrames(for: 0.1)
        precondition(log.builds.count == 2 && log.appearances == 1 &&
                     at(log.samples.last, trigger: 2, x: x1, y: y1),
                     "[\(scenario.rawValue)] repeated equal trigger restarted or recreated content")

        switch scenario {
        case .cubic:
            print("SWIFTUI_KEYFRAME_RETARGET_CUBIC_PASS prior=120,-80 momentum=both target=exact tracks=independent")
        case .spring:
            print("SWIFTUI_KEYFRAME_RETARGET_SPRING_PASS prior=120,-80 momentum=both target=exact tracks=independent")
        case .explicit:
            print("SWIFTUI_KEYFRAME_RETARGET_OVERRIDE_PASS explicit=preserved target=exact")
        case .settled:
            print("SWIFTUI_KEYFRAME_RETARGET_SETTLED_PASS terminal=rest target=exact")
        }
    }
}
