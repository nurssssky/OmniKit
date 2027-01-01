import SwiftUI
import UIKit

private struct DoubleSegment: KeyframeTrackContent {
    typealias Value = Double
    let end: Double
    var body: some KeyframeTrackContent<Double> {
        LinearKeyframe(end, duration: 1)
    }
}

private struct CustomSequence: Keyframes {
    typealias Value = Double
    var body: some Keyframes<Double> {
        KeyframeTrack {
            MoveKeyframe(2.0)
            for x in [4.0, 6.0] { DoubleSegment(end: x) }
            CubicKeyframe(14.0, duration: 2, startVelocity: 4, endVelocity: 0)
        }
    }
}

private struct FramePoint: Animatable {
    var x: Double
    var y: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(x, y) }
        set { x = newValue.first; y = newValue.second }
    }
}

private struct FrameRoot {
    var width: Double = 4
    var point = FramePoint(x: 0, y: 1)
    var untouched = "constant"
}

private final class FrameLog: @unchecked Sendable {
    var builds: [Double] = []
    var values: [Double] = []
    var appearances = 0
}

extension SwiftUIClient {
    @MainActor
    static func verifyKeyframeTimeline() {
        let scalar = KeyframeTimeline(initialValue: 1.0) { CustomSequence() }
        precondition(scalar.duration == 4)
        precondition(scalar.value(time: 0) == 2 && scalar.value(time: 0.5) == 3)
        precondition(scalar.value(time: 1) == 4 && scalar.value(time: 1.5) == 5)
        precondition(scalar.value(time: 2) == 6 && scalar.value(progress: 0.75) == 11)
        precondition(scalar.value(time: 4) == 14 && scalar.value(time: 8) == 14)

        let multiple = KeyframeTimeline(initialValue: FrameRoot()) {
            KeyframeTrack(\.width) {
                LinearKeyframe(12, duration: 1)
                MoveKeyframe(13)
            }
            KeyframeTrack(\.point) {
                LinearKeyframe(FramePoint(x: 10, y: 5), duration: 2)
            }
        }
        let middle = multiple.value(time: 1)
        precondition(multiple.duration == 2 && multiple.value(progress: 0.25).width == 8)
        precondition(middle.width == 13 && middle.point.x == 5 && middle.point.y == 3)
        let end = multiple.value(progress: 1)
        precondition(end.width == 13 && end.point.x == 10 && end.point.y == 5 && end.untouched == "constant")

        func conditional(_ first: Bool) -> KeyframeTimeline<Double> {
            KeyframeTimeline(initialValue: 0.0) {
                if first {
                    LinearKeyframe(10, duration: 1, timingCurve: .easeIn)
                } else {
                    MoveKeyframe(-1)
                }
                for x in [20.0, 30.0] { LinearKeyframe(x, duration: 1) }
            }
        }
        let ease = conditional(true)
        precondition(ease.duration == 3 && ease.value(time: 0.5) == 10 * UnitCurve.easeIn.value(at: 0.5))
        let moved = conditional(false)
        precondition(moved.duration == 2 && moved.value(time: 0) == -1 && moved.value(time: 1.5) == 25)
        let spring = Spring(duration: 0.5, bounce: 0.2)
        let motion = KeyframeTimeline(initialValue: 4.0) {
            SpringKeyframe(15.0, duration: 0.5, spring: spring, startVelocity: 3)
        }
        for tick in 1...19 {
            let time = Double(tick) / 40
            let expected = 4 + spring.value(target: 11.0, initialVelocity: 3, time: time)
            precondition(abs(motion.value(time: time) - expected) < 1e-8)
        }
        precondition(motion.value(time: 0.5) == 15)
        print("SWIFTUI_TIMELINE_PASS move=2 linear=3,5 cubic=11 parallel=13,5,3 branches=2 spring=19")
    }

    @MainActor
    static func verifyKeyframePlayback() {
        let log = FrameLog()
        func fixture(trigger: Int) -> some View {
            Color.purple.frame(width: 20, height: 7).onAppear { log.appearances += 1 }
                .keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, value in
                    let _ = log.values.append(value)
                    view.opacity(value)
                } keyframes: { current in
                    let _ = log.builds.append(current)
                    LinearKeyframe(trigger == 1 ? 0.25 : 0.75, duration: 0.2)
                }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 90))
        let host = UIHostingController(rootView: fixture(trigger: 0))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func update(_ trigger: Int) {
            host.rootView = fixture(trigger: trigger)
            host.view.layoutIfNeeded()
        }
        host.view.layoutIfNeeded()
        runFrames { log.appearances == 1 }
        precondition(log.builds.isEmpty && log.values.last == 1)
        update(1)
        runFrames { log.values.last == 0.25 }
        precondition(log.builds == [1] && log.values.last == 0.25)
        precondition(log.values.contains { $0 > 0.25 && $0 < 1 })
        update(1)
        runFrames(for: 0.06)
        precondition(log.builds == [1])
        update(2)
        runFrames { log.values.last == 0.75 }
        precondition(log.builds == [1, 0.25] && log.values.last == 0.75 && log.appearances == 1)
        update(1)
        runFrames { log.values.last.map { $0 < 0.75 } == true }
        update(2)
        runFrames { log.builds.count == 4 && log.values.last == 0.75 }
        precondition(log.builds.count == 4 && log.builds[2] == 0.75)
        precondition(log.builds[3] > 0.25 && log.builds[3] < 0.75 && log.values.last == 0.75)
        host.view.removeFromSuperview()

        let once = FrameLog()
        let content = Color.green.keyframeAnimator(initialValue: 3.0, repeating: false) { view, value in
            let _ = once.values.append(value)
            view.frame(width: CGFloat(value), height: 8)
        } keyframes: { _ in
            MoveKeyframe(7.0)
            LinearKeyframe(11.0, duration: 0.15)
        }
        let oneHost = UIHostingController(rootView: content)
        window.addSubview(oneHost.view)
        oneHost.view.frame = window.bounds
        oneHost.view.layoutIfNeeded()
        runFrames { once.values.last == 11 }
        precondition(once.values.last == 11)
        let finalCount = once.values.count
        runFrames(for: 0.12)
        precondition(once.values.count == finalCount)
        oneHost.view.removeFromSuperview()

        let loop = FrameLog()
        let repeating = KeyframeAnimator(initialValue: 0.0, repeating: true) { value in
            let _ = loop.values.append(value)
            Color.blue.frame(width: 8, height: 8).opacity(value)
        } keyframes: { _ in
            LinearKeyframe(1.0, duration: 0.16)
        }
        let loopHost = UIHostingController(rootView: AnyView(repeating))
        window.addSubview(loopHost.view)
        loopHost.view.frame = window.bounds
        loopHost.view.layoutIfNeeded()
        func cycles() -> Int {
            zip(loop.values, loop.values.dropFirst()).filter { $0 > $1 }.count
        }
        runFrames { cycles() >= 2 }
        precondition(cycles() >= 2 && loop.values.allSatisfy { $0 >= 0 && $0 < 1 })
        loopHost.rootView = AnyView(Color.clear)
        loopHost.view.layoutIfNeeded()
        runFrames(for: 0.05)
        let stopped = loop.values.count
        runFrames(for: 0.18)
        precondition(loop.values.count == stopped)
        loopHost.view.removeFromSuperview()
        print("SWIFTUI_KEYFRAMES_PASS triggers=1,2 retained=0.25 final=0.75 interrupted=true appearances=1 once=11 repeat=stopped")
    }
}
