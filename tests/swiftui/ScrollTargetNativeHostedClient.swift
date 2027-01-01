import Combine
import Foundation
import SwiftUI
import UIKit

// Owned mounted public ScrollTargetBehavior fixture. A custom public wrapper
// receives the *actual* adapter-provided context on native viewport resize,
// invokes the 139 automatic/explicit policies and records their results. No
// drag, velocity, input simulation, private UI inspection or provider state.
private enum FixtureAxis: String, Equatable { case vertical, horizontal }

private struct Observation {
    let original: CGFloat
    let one: CGFloat
    let few: CGFloat
    let never: CGFloat
    let automatic: CGFloat
    let viewport: CGFloat
    let content: CGFloat
    let axesCorrect: Bool
    let classesCorrect: Bool
    let velocityZero: Bool
    var controlsDifferent: Bool { abs(never - few) >= 40 && abs(few - one) >= 25 }
    var ready: Bool { axesCorrect && classesCorrect && velocityZero && controlsDifferent }
}

private final class BehaviorLog {
    var requestedViewport: CGFloat?
    var observations: [Observation] = []
}
private final class ViewportOwner: ObservableObject {
    @Published var viewport: CGFloat = 100
}

private struct AutomaticWitness: ScrollTargetBehavior {
    let axis: FixtureAxis
    let horizontal: UserInterfaceSizeClass
    let vertical: UserInterfaceSizeClass
    let log: BehaviorLog

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let isVertical = axis == .vertical
        let viewport = isVertical ? context.containerSize.height : context.containerSize.width
        guard let requested = log.requestedViewport, abs(viewport - requested) <= 1,
              !log.observations.contains(where: { $0.ready }) else { return }
        func scalar(_ rect: CGRect) -> CGFloat { isVertical ? rect.minY : rect.minX }
        var proposed = target
        let original = scalar(context.originalTarget.rect)
        // Request far ahead to discriminate the explicit controls without
        // synthesizing a public gesture or inventing an actual native velocity.
        if isVertical { proposed.rect.origin.y = original + 360 }
        else { proposed.rect.origin.x = original + 360 }
        var one = proposed, few = proposed, never = proposed, automatic = proposed
        ViewAlignedScrollTargetBehavior(limitBehavior: .alwaysByOne).updateTarget(&one, context: context)
        ViewAlignedScrollTargetBehavior(limitBehavior: .alwaysByFew).updateTarget(&few, context: context)
        ViewAlignedScrollTargetBehavior(limitBehavior: .never).updateTarget(&never, context: context)
        ViewAlignedScrollTargetBehavior(limitBehavior: .automatic).updateTarget(&automatic, context: context)
        let observation = Observation(
            original: original, one: scalar(one.rect), few: scalar(few.rect), never: scalar(never.rect),
            automatic: scalar(automatic.rect), viewport: viewport,
            content: isVertical ? context.contentSize.height : context.contentSize.width,
            axesCorrect: isVertical ? context.axes == .vertical : context.axes == .horizontal,
            classesCorrect: context.horizontalSizeClass == horizontal && context.verticalSizeClass == vertical,
            velocityZero: context.velocity == .zero
        )
        log.observations.append(observation)
        // Apply only after the actual geometry and candidate controls prove
        // the context is suitable. The outer provider applies this target to
        // the actual native scroll, preserving its own UIKit delegate.
        if observation.ready { target = automatic }
    }
}

private struct AutomaticProbeView: View {
    @ObservedObject var owner: ViewportOwner
    let axis: FixtureAxis
    let horizontal: UserInterfaceSizeClass
    let vertical: UserInterfaceSizeClass
    let log: BehaviorLog

    var body: some View {
        Group {
            if axis == .vertical {
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        ForEach(0..<10) { _ in Color.green.frame(width: 120, height: 50) }
                    }.scrollTargetLayout()
                }.frame(width: 120, height: owner.viewport)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(0..<10) { _ in Color.orange.frame(width: 50, height: 120) }
                    }.scrollTargetLayout()
                }.frame(width: owner.viewport, height: 120)
            }
        }
        .scrollTargetBehavior(AutomaticWitness(axis: axis, horizontal: horizontal, vertical: vertical, log: log))
        .environment(\.horizontalSizeClass, horizontal)
        .environment(\.verticalSizeClass, vertical)
    }
}

@MainActor
private func ownedScrolls(in view: UIView) -> [UIScrollView] {
    ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap { ownedScrolls(in: $0) }
}

@MainActor
private func wait(_ host: UIView, _ predicate: () -> Bool) -> Bool {
    let deadline = ProcessInfo.processInfo.systemUptime + 3
    var stable = 0
    repeat {
        host.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.025))
        host.layoutIfNeeded()
        if predicate() {
            stable += 1
            if stable == 3 { return true }
        } else { stable = 0 }
    } while ProcessInfo.processInfo.systemUptime < deadline
    return false
}

@MainActor
private func runAutomatic(axis: FixtureAxis, compact: Bool) -> Bool {
    // Deliberately contrast axis and perpendicular size classes so the
    // old horizontal-only policy would fail a genuine vertical context.
    let horizontal: UserInterfaceSizeClass = (axis == .horizontal) == compact ? .compact : .regular
    let vertical: UserInterfaceSizeClass = (axis == .vertical) == compact ? .compact : .regular
    let label = "axis=\(axis.rawValue) class=\(compact ? "compact" : "regular")"
    let owner = ViewportOwner(), log = BehaviorLog()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 260))
    let host = UIHostingController(rootView: AutomaticProbeView(owner: owner, axis: axis, horizontal: horizontal, vertical: vertical, log: log))
    window.addSubview(host.view)
    host.view.frame = window.bounds
    defer { host.view.removeFromSuperview() }
    var target: UIScrollView?
    func axisCoordinate(_ point: CGPoint) -> CGFloat { axis == .vertical ? point.y : point.x }
    func axisDimension(_ size: CGSize) -> CGFloat { axis == .vertical ? size.height : size.width }
    func geometryReady(_ size: CGFloat) -> Bool {
        let found = ownedScrolls(in: host.view)
        guard let scroll = target, found.count == 1, found.first === scroll, scroll.window === window,
              !scroll.isDragging, !scroll.isDecelerating,
              abs(axisDimension(scroll.bounds.size) - size) <= 1,
              abs(axisDimension(scroll.contentSize) - 500) <= 1 else { return false }
        return true
    }
    guard wait(host.view, {
        let found = ownedScrolls(in: host.view)
        if target == nil && found.count == 1 { target = found[0] }
        return geometryReady(100)
    }), let scroll = target else {
        print("SCROLL_TARGET_NATIVE_PREREQUISITE_FAILED \(label) stage=mount")
        return false
    }
    let initialDelegate = scroll.delegate
    log.requestedViewport = 120
    owner.viewport = 120
    host.view.setNeedsLayout()
    guard wait(host.view, { geometryReady(120) && log.observations.contains(where: { $0.ready }) }),
          let sample = log.observations.first(where: { $0.ready }) else {
        let last = log.observations.last
        print("SCROLL_TARGET_NATIVE_PREREQUISITE_FAILED \(label) stage=context viewport=\(scroll.bounds.size) content=\(scroll.contentSize) observations=\(log.observations.count) last=\(String(describing: last))")
        return false
    }
    let expected = compact ? sample.few : sample.never
    print("SCROLL_TARGET_NATIVE_CONTEXT_READY \(label) controls=distinct environment=observed velocity=zero original=\(sample.original) one=\(sample.one) few=\(sample.few) never=\(sample.never) automatic=\(sample.automatic)")
    guard abs(sample.automatic - expected) <= 0.001 else {
        print("SCROLL_TARGET_NATIVE_AUTOMATIC_MISMATCH \(label) actual=\(sample.automatic) expected=\(expected)")
        return false
    }
    let inset = scroll.adjustedContentInset
    let lower = axis == .vertical ? -inset.top : -inset.left
    let endInset = axis == .vertical ? inset.bottom : inset.right
    let upper = max(lower, axisDimension(scroll.contentSize) + endInset - axisDimension(scroll.bounds.size))
    let expectedNative = min(upper, max(lower, expected))
    guard wait(host.view, { geometryReady(120) && abs(axisCoordinate(scroll.contentOffset) - expectedNative) <= 1 }),
          scroll.delegate === initialDelegate else {
        print("SCROLL_TARGET_NATIVE_APPLY_MISMATCH \(label) offset=\(axisCoordinate(scroll.contentOffset)) expected=\(expectedNative) delegateSame=\(scroll.delegate === initialDelegate)")
        return false
    }
    print("SCROLL_TARGET_NATIVE_AUTOMATIC_PASS \(label) applied=\(compact ? "few" : "never") delegate=preserved")
    return true
}

@MainActor
private func runPaging() -> Bool {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 260))
    func base() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(0..<4) { _ in Color.purple.frame(width: 100, height: 80) }
            }
        }.frame(width: 100, height: 80)
    }
    // First calibrate the actual native default with an unmodified owned view.
    let control = UIHostingController(rootView: base())
    window.addSubview(control.view)
    control.view.frame = window.bounds
    var defaultScroll: UIScrollView?
    let calibrated = wait(control.view) {
        let owned = ownedScrolls(in: control.view)
        if owned.count == 1 { defaultScroll = owned[0] }
        return defaultScroll?.window === window && defaultScroll?.isPagingEnabled == false &&
            abs((defaultScroll?.contentSize.width ?? 0) - 400) <= 1
    }
    control.view.removeFromSuperview()
    guard calibrated else { print("SCROLL_TARGET_NATIVE_PREREQUISITE_FAILED axis=horizontal stage=paging-control"); return false }
    let host = UIHostingController(rootView: base().scrollTargetBehavior(PagingScrollTargetBehavior()))
    window.addSubview(host.view)
    host.view.frame = window.bounds
    var target: UIScrollView?
    guard wait(host.view, {
        let owned = ownedScrolls(in: host.view)
        if owned.count == 1 { target = owned[0] }
        return target?.window === window && target?.isPagingEnabled == true &&
            abs((target?.contentSize.width ?? 0) - 400) <= 1
    }), let scroll = target else {
        host.view.removeFromSuperview()
        print("SCROLL_TARGET_NATIVE_PREREQUISITE_FAILED axis=horizontal stage=paging-mount")
        return false
    }
    host.view.removeFromSuperview()
    guard wait(host.view, { !scroll.isPagingEnabled && scroll.window == nil }) else {
        print("SCROLL_TARGET_NATIVE_PAGING_MISMATCH stage=restore value=\(scroll.isPagingEnabled)")
        return false
    }
    print("SCROLL_TARGET_NATIVE_PAGING_PASS enabled=true restored=true no_gesture=true")
    return true
}

@main
struct ScrollTargetNativeHostedClient {
    @MainActor
    static func main() {
        let mode = CommandLine.arguments.dropFirst().first ?? "automatic"
        var passed = true
        switch mode {
        case "automatic":
            for axis in [FixtureAxis.vertical, .horizontal] {
                for compact in [true, false] {
                    if !runAutomatic(axis: axis, compact: compact) { passed = false }
                }
            }
        case "vertical-compact": passed = runAutomatic(axis: .vertical, compact: true)
        case "vertical-regular": passed = runAutomatic(axis: .vertical, compact: false)
        case "horizontal-compact": passed = runAutomatic(axis: .horizontal, compact: true)
        case "horizontal-regular": passed = runAutomatic(axis: .horizontal, compact: false)
        case "paging": passed = runPaging()
        default: passed = false
        }
        guard passed else { print("SCROLL_TARGET_NATIVE_NOT_PASS mode=\(mode)"); exit(1) }
        print("SCROLL_TARGET_NATIVE_COMPLETE mode=\(mode)")
    }
}
