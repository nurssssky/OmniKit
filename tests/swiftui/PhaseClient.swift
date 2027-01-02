import SwiftUI
import UIKit

private final class PhaseLog {
    var rendered: [Int] = []
    var requested: [Int] = []
    var triggers: [Int] = []
    var times: [TimeInterval] = []
    var appearances = 0

    func record(_ phase: Int) {
        if rendered.last != phase { rendered.append(phase) }
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyPhases() {
        let log = PhaseLog()
        func fixture(trigger: Int) -> some View {
            Color.purple.frame(width: 20, height: 7).onAppear { log.appearances += 1 }
                .phaseAnimator([0, 1, 2], trigger: trigger) { view, phase in
                    let _ = log.record(phase)
                    view.offset(x: CGFloat(phase))
                } animation: { phase in
                    log.requested.append(phase)
                    log.triggers.append(trigger)
                    log.times.append(ProcessInfo.processInfo.systemUptime)
                    return .linear(duration: 0.06)
                }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 100))
        let host = UIHostingController(rootView: fixture(trigger: 0))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        runFrames(for: 0.08)
        precondition(log.rendered == [0] && log.requested.isEmpty)
        host.rootView = fixture(trigger: 1)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        runFrames { log.rendered.count >= 4 }
        precondition(log.rendered == [0, 1, 2, 0] && log.requested == [1, 2, 0], "phases=\(log.rendered) animations=\(log.requested)")
        precondition(log.triggers == [1, 1, 1] && log.times[2] - log.times[0] >= 0.11)
        host.rootView = fixture(trigger: 1)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        runFrames(for: 0.09)
        precondition(log.requested == [1, 2, 0])
        host.rootView = fixture(trigger: 2)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        runFrames { log.rendered.count >= 7 }
        precondition(log.rendered == [0, 1, 2, 0, 1, 2, 0] && log.appearances == 1)
        precondition(log.triggers == [1, 1, 1, 2, 2, 2])
        host.view.removeFromSuperview()

        let loop = PhaseLog()
        let content = PhaseAnimator([4, 9]) { value in
            let _ = loop.record(value)
            Color.red.frame(width: CGFloat(value), height: 7)
        } animation: { value in
            loop.requested.append(value)
            return value == 4 ? nil : .linear(duration: 0.06)
        }
        let loopHost = UIHostingController(rootView: AnyView(content))
        window.addSubview(loopHost.view)
        loopHost.view.frame = window.bounds
        loopHost.view.layoutIfNeeded()
        runFrames { loop.rendered.count >= 5 }
        precondition(loop.rendered.prefix(5) == [4, 9, 4, 9, 4], "loop=\(loop.rendered)")
        loopHost.rootView = AnyView(Color.clear)
        loopHost.view.setNeedsLayout()
        loopHost.view.layoutIfNeeded()
        runFrames(for: 0.06)
        let count = loop.requested.count
        runFrames(for: 0.15)
        precondition(loop.requested.count == count)
        loopHost.view.removeFromSuperview()
        print("SWIFTUI_PHASE_PASS trigger=0,1,2,0 twice=true appearances=1 loop=4,9,4,9,4 detached=true")
    }

    @MainActor
    static func verifyCompletionTiming() {
        let start = ProcessInfo.processInfo.systemUptime
        func elapsed() -> Double { ProcessInfo.processInfo.systemUptime - start }
        var events: [String] = []
        var delays: [String: Double] = [:]
        func record(_ name: String) {
            precondition(Thread.isMainThread)
            events.append(name)
            delays[name] = elapsed()
        }

        let animation = Animation.linear(duration: 0.12).delay(0.06).speed(2)
        let result = withAnimation(animation, completionCriteria: .logicallyComplete) {
            29
        } completion: { record("curve") }
        var disabled = Transaction(animation: .linear(duration: 10))
        disabled.disablesAnimations = true
        disabled.addAnimationCompletion { record("disabled") }
        var absent = Transaction()
        absent.addAnimationCompletion { record("nil") }
        // Repeat count 2 includes one forward and one reverse leg (0.06s).
        var repeated = Transaction(animation: .linear(duration: 0.03).repeatCount(2, autoreverses: true))
        repeated.addAnimationCompletion(criteria: .removed) { record("repeated") }
        var endless = Transaction(animation: .linear(duration: 0.01).repeatForever())
        endless.addAnimationCompletion { record("infinite") }
        var spring = Transaction(animation: .spring(response: 0.10, dampingFraction: 0.40, blendDuration: 0))
        spring.addAnimationCompletion(criteria: .logicallyComplete) { record("logical") }
        spring.addAnimationCompletion(criteria: .removed) { record("removed") }
        precondition(result == 29 && events.isEmpty)
        runFrames { events.count >= 6 }
        precondition(events == ["disabled", "nil", "repeated", "curve", "logical", "removed"],
                     "completion order=\(events) delays=\(delays)")
        precondition(delays["curve"]! >= 0.085 && delays["repeated"]! >= 0.055)
        precondition(delays["logical"]! >= 0.095 && delays["removed"]! >= 0.25)
        runFrames(for: 0.07)
        precondition(events.count == 6)
        print("SWIFTUI_COMPLETION_PASS disabled=nil curve=delayed speed=2 repeated=2 spring=logical,removed once=true")
    }
}
