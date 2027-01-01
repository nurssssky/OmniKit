// Owned source-linked regression draft for ScrollGeometry/ScrollPhase.
// Uses only public SwiftUI and UIKit APIs. No device or third-party app access.
import Foundation
import SwiftUI
import UIKit

private struct GeometryEvent: Equatable {
    let generation: Int
    let old: Int
    let new: Int
}

private struct GeometrySample {
    let generation: Int
    let offset: CGFloat
    let time: TimeInterval
}

private struct PhaseEvent {
    let generation: Int
    let old: ScrollPhase
    let new: ScrollPhase
    let offset: CGPoint
    let time: TimeInterval
}

@MainActor
private func waitFor(_ host: UIView, _ label: String, timeout: TimeInterval = 2,
                     until ready: () -> Bool) {
    let deadline = ProcessInfo.processInfo.systemUptime + timeout
    while !ready() && ProcessInfo.processInfo.systemUptime < deadline {
        host.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.005))
    }
    precondition(ready(), "Scroll observation did not settle: \(label)")
}

@MainActor
private func sleepMain(_ seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

@MainActor
private func scrolls(in view: UIView) -> [UIScrollView] {
    var values = view.subviews.compactMap { $0 as? UIScrollView }
    for child in view.subviews { values += scrolls(in: child) }
    return values
}

@main
struct ScrollObservationLifecycleClient {
    @MainActor
    static func main() {
        let mode = CommandLine.arguments.dropFirst().first ?? "all"
        switch mode {
        case "siblings": verifySiblingGeometryAndDirectionalInsets()
        case "lifecycle": verifyGeometryDeduplicationAndPhaseLifecycle()
        case "all":
            verifySiblingGeometryAndDirectionalInsets()
            verifyGeometryDeduplicationAndPhaseLifecycle()
        default: preconditionFailure("Use all, siblings or lifecycle")
        }
        print("SWIFTUI_SCROLL_OBSERVATION_SOURCE_COMPLETE mode=\(mode)")
    }

    @MainActor
    private static func verifyGeometryDeduplicationAndPhaseLifecycle() {
        var samples: [GeometrySample] = []
        var changes: [GeometryEvent] = []
        var phases: [PhaseEvent] = []

        func fixture(_ generation: Int) -> some View {
            ScrollView {
                Color.blue.frame(width: 120, height: 420)
            }
            .frame(width: 120, height: 100)
            .onScrollGeometryChange(for: Int.self, of: { geometry in
                precondition(geometry.containerSize == CGSize(width: 120, height: 100))
                precondition(geometry.contentSize == CGSize(width: 120, height: 420))
                samples.append(GeometrySample(generation: generation,
                                               offset: geometry.contentOffset.y,
                                               time: ProcessInfo.processInfo.systemUptime))
                // Transform equality, not just exact CGPoint equality.
                return Int(floor(geometry.contentOffset.y / 10))
            }, action: { old, new in
                changes.append(GeometryEvent(generation: generation, old: old, new: new))
            })
            .onScrollPhaseChange { old, new, context in
                precondition(context.geometry.containerSize.height == 100)
                precondition(context.velocity == nil, "Programmatic movement should not invent drag velocity")
                phases.append(PhaseEvent(generation: generation, old: old, new: new,
                                         offset: context.geometry.contentOffset,
                                         time: ProcessInfo.processInfo.systemUptime))
            }
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 280, height: 240))
        let host = UIHostingController(rootView: fixture(1))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        defer { host.view.removeFromSuperview() }
        waitFor(host.view, "initial geometry") { samples.contains { $0.generation == 1 } }
        let targets = scrolls(in: host.view).filter { $0.contentSize.height == 420 && $0.bounds.height == 100 }
        precondition(targets.count == 1, "Expected a unique owned test ScrollView")
        let scroll = targets[0]
        precondition(scroll.contentOffset == .zero)
        precondition(changes.isEmpty && phases.isEmpty, "Initial samples must not emit a value transition")

        func move(_ y: CGFloat, generation: Int) {
            let count = samples.count
            scroll.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            waitFor(host.view, "offset \(y), generation \(generation)") {
                samples.dropFirst(count).contains { $0.generation == generation && $0.offset == y }
            }
        }

        move(3, generation: 1)
        move(7, generation: 1)
        precondition(changes.isEmpty)
        move(10, generation: 1)
        waitFor(host.view, "first bucket change") { changes.count == 1 }
        move(19, generation: 1)
        precondition(changes == [GeometryEvent(generation: 1, old: 0, new: 1)])
        move(21, generation: 1)
        waitFor(host.view, "second bucket change") { changes.count == 2 }
        precondition(changes == [GeometryEvent(generation: 1, old: 0, new: 1),
                                 GeometryEvent(generation: 1, old: 1, new: 2)])
        waitFor(host.view, "settled phase") { phases.last?.new == .idle }
        print("SWIFTUI_SCROLL_TRANSFORM_PASS offsets=3,7,10,19,21 buckets=0:1,1:2 initial=silent")

        // Remove the owner while a confirmation timer is pending, not merely
        // after idle. The detached marker must not receive a late callback.
        let detachStart = phases.count
        move(51, generation: 1)
        waitFor(host.view, "pending phase before detach") {
            phases.dropFirst(detachStart).contains { $0.new == .animating }
        }
        precondition(phases.last?.new == .animating, "Inconclusive: detached after idle")
        host.view.removeFromSuperview()
        let phaseCount = phases.count
        let geometryCount = changes.count
        sleepMain(0.22)
        precondition(phases.count == phaseCount && changes.count == geometryCount)
        scroll.setContentOffset(CGPoint(x: 0, y: 61), animated: false)
        sleepMain(0.10)
        precondition(phases.count == phaseCount && changes.count == geometryCount,
                     "Detached view still received scroll observations")

        let sampleCount = samples.count
        window.addSubview(host.view)
        host.view.frame = window.bounds
        waitFor(host.view, "reattached geometry") { samples.count > sampleCount }
        precondition(changes.count == geometryCount && phases.count == phaseCount,
                     "Reattachment must sample current offset silently")
        let current = scroll.contentOffset.y
        let next = current + 10
        move(next, generation: 1)
        waitFor(host.view, "reattached value transition") { changes.count == geometryCount + 1 }
        precondition(changes.last == GeometryEvent(generation: 1,
                                                   old: Int(floor(current / 10)),
                                                   new: Int(floor(next / 10))))
        waitFor(host.view, "reattached phase completion") { phases.last?.new == .idle }
        print("SWIFTUI_SCROLL_PENDING_DETACH_PASS late=none detached=none reattached=silent,active")

        // Recreate the client closure, keeping view identity. During the
        // provider's 80ms no-movement confirmation, no new movement should
        // occur. The final idle event belongs to the newest installed closure.
        let phaseStart = phases.count
        let priorChangeCount = changes.count
        let oldBucket = Int(floor(scroll.contentOffset.y / 10))
        let switchY = scroll.contentOffset.y + 10
        let switchBucket = Int(floor(switchY / 10))
        move(switchY, generation: 1)
        waitFor(host.view, "old callback enters animating") {
            phases.dropFirst(phaseStart).contains { $0.new == .animating && $0.generation == 1 }
        }
        let began = phases.dropFirst(phaseStart).last { $0.new == .animating }!
        precondition(began.old == .idle && began.offset.y == switchY)
        host.rootView = fixture(2)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        waitFor(host.view, "replacement callback observed") {
            samples.contains { $0.generation == 2 }
        }
        let replacement = samples.first { $0.generation == 2 }!
        waitFor(host.view, "idle confirmation") {
            phases.dropFirst(phaseStart).contains { $0.new == .idle }
        }
        let ended = phases.dropFirst(phaseStart).first { $0.new == .idle }!
        // If a slow host missed the debounce window this test has not proved
        // stale callback behavior. Do not silently pass on that timing.
        precondition(replacement.time + 0.005 < ended.time,
                     "Inconclusive: replacement did not settle before idle confirmation")
        precondition(ended.generation == 2 && ended.old == .animating && ended.offset.y == switchY,
                     "Idle confirmation invoked the stale callback from the previous view configuration")
        precondition(changes.last == GeometryEvent(generation: 1, old: oldBucket, new: switchBucket))
        precondition(changes.count == priorChangeCount + 1,
                     "Replacing a closure must not reset or duplicate the current bucket")
        move(switchY + 10, generation: 2)
        waitFor(host.view, "fresh geometry action") { changes.count == priorChangeCount + 2 }
        precondition(changes.last == GeometryEvent(generation: 2, old: switchBucket,
                                                   new: Int(floor((switchY + 10) / 10))))
        waitFor(host.view, "second settled phase") { phases.last?.new == .idle }
        print("SWIFTUI_SCROLL_PHASE_UPDATE_PASS callback=1:2 geometry=continuous idle=fresh")
    }

    @MainActor
    private static func verifySiblingGeometryAndDirectionalInsets() {
        var leftSamples: [ScrollGeometry] = []
        var rightSamples: [ScrollGeometry] = []
        var leftChanges: [ScrollGeometry] = []
        var rightChanges: [ScrollGeometry] = []

        let contents = HStack(spacing: 24) {
            ScrollView { Color.red.frame(width: 90, height: 240) }
                .frame(width: 90, height: 80)
                .onScrollGeometryChange(for: ScrollGeometry.self, of: { value in
                    leftSamples.append(value)
                    return value
                }, action: { _, new in leftChanges.append(new) })
            ScrollView { Color.blue.frame(width: 90, height: 300) }
                .frame(width: 90, height: 80)
                .onScrollGeometryChange(for: ScrollGeometry.self, of: { value in
                    rightSamples.append(value)
                    return value
                }, action: { _, new in rightChanges.append(new) })
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 280, height: 180))
        let host = UIHostingController(rootView: contents)
        window.addSubview(host.view)
        host.view.frame = window.bounds
        defer { host.view.removeFromSuperview() }
        waitFor(host.view, "sibling initial geometry") { !leftSamples.isEmpty && !rightSamples.isEmpty }
        let all = scrolls(in: host.view)
        let leftTargets = all.filter { $0.contentSize.height == 240 && $0.bounds.height == 80 }
        let rightTargets = all.filter { $0.contentSize.height == 300 && $0.bounds.height == 80 }
        precondition(leftTargets.count == 1 && rightTargets.count == 1)
        let left = leftTargets[0], right = rightTargets[0]
        precondition(left !== right)
        precondition(leftSamples.last?.contentSize.height == 240 && rightSamples.last?.contentSize.height == 300)
        precondition(leftChanges.isEmpty && rightChanges.isEmpty)
        let leftDelegate = left.delegate
        let rightDelegate = right.delegate

        left.setContentOffset(CGPoint(x: 0, y: 20), animated: false)
        waitFor(host.view, "left only") { leftChanges.last?.contentOffset.y == 20 }
        precondition(rightChanges.isEmpty)
        let leftCount = leftChanges.count
        right.setContentOffset(CGPoint(x: 0, y: 30), animated: false)
        waitFor(host.view, "right only") { rightChanges.last?.contentOffset.y == 30 }
        precondition(leftChanges.count == leftCount)

        // Exercise actual UIKit adjusted insets and RTL mapping, not merely
        // constructing ScrollGeometry as a value with hand-picked fields.
        right.semanticContentAttribute = .forceRightToLeft
        precondition(right.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        right.contentInsetAdjustmentBehavior = .never
        right.contentInset = UIEdgeInsets(top: 2, left: 7, bottom: 3, right: 11)
        waitFor(host.view, "RTL directional insets") {
            guard let g = rightChanges.last else { return false }
            return g.contentInsets.leading == 11 && g.contentInsets.trailing == 7
                && g.contentInsets.top == 2 && g.contentInsets.bottom == 3
        }
        let actual = rightChanges.last!
        precondition(actual.containerSize == right.bounds.size)
        precondition(actual.contentOffset == right.contentOffset)
        precondition(actual.bounds == CGRect(origin: actual.contentOffset, size: actual.containerSize))
        let intersection = actual.bounds.intersection(CGRect(origin: .zero, size: actual.contentSize))
        precondition(actual.visibleRect == (intersection.isNull ? .zero : intersection))
        precondition(leftChanges.count == leftCount, "Sibling geometry reacted to other scroll's insets")
        precondition(left.delegate === leftDelegate && right.delegate === rightDelegate,
                     "Observer replaced a native scroll delegate")
        print("SWIFTUI_SCROLL_SIBLING_INSETS_PASS left=20 right=30 rtl=11,7 viewport=actual delegate=preserved")
    }
}
