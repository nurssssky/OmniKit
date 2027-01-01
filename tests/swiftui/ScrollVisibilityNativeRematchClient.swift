import Foundation
import SwiftUI
import UIKit

// Owned-source integration witness. Uses the real public modifier, actual
// UIKit views/scrolls and the actual production ScrollAttachment marker.
// Transparently wrap only this owned marker's configuration to establish
// restore/update ordering; no synthetic touch/press/event dispatch.
@MainActor
private final class VisibilityTrace {
    enum Event: Equatable {
        case restore(String)
        case update(String)
        case queuedTurn(String)
    }
    let a: UIScrollView
    let b: UIScrollView
    var events: [Event] = []
    init(a: UIScrollView, b: UIScrollView) { self.a = a; self.b = b }
    func target(_ scroll: UIScrollView) -> String {
        if scroll === a { return "A" }
        if scroll === b { return "B" }
        return "unexpected"
    }
}

@MainActor
private protocol OwnedVisibilityMarker: AnyObject {
    var ownedView: UIView { get }
    func traceConfiguration(_ trace: VisibilityTrace)
    func refreshOwnedAttachment()
}

extension ScrollAttachment.Marker: OwnedVisibilityMarker {
    fileprivate var ownedView: UIView { self }

    fileprivate func traceConfiguration(_ trace: VisibilityTrace) {
        // Observe exact real callbacks from the existing provider modifier.
        // Every original configuration field and callback is preserved.
        guard let original = configuration else { preconditionFailure("No owner configuration") }
        configuration = ScrollAttachment(
            initial: original.initial,
            observesChanges: original.observesChanges,
            inContent: original.inContent,
            allowsCenteredContent: original.allowsCenteredContent,
            restore: { scroll, sample in
                let target = trace.target(scroll)
                trace.events.append(.restore(target))
                // Sentinel precedes the original queued false. Only a new
                // actual update before this sentinel proves same-turn rematch.
                DispatchQueue.main.async { trace.events.append(.queuedTurn(target)) }
                original.restore?(scroll, sample)
            },
            outsideScroll: original.outsideScroll,
            pan: original.pan,
            update: { scroll, marker, sample in
                trace.events.append(.update(trace.target(scroll)))
                original.update(scroll, marker, &sample)
            }
        )
    }

    fileprivate func refreshOwnedAttachment() { refresh(match: true) }
}

@MainActor
private final class VisibilityLog {
    var values: [Bool] = []
}

@MainActor
private final class NativeVisibilityHarness {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 160))
    let a = UIScrollView(frame: CGRect(x: 0, y: 0, width: 120, height: 100))
    let b = UIScrollView(frame: CGRect(x: 150, y: 0, width: 120, height: 100))
    let log = VisibilityLog()
    let host: UIHostingController<AnyView>
    let trace: VisibilityTrace
    private(set) var marker: OwnedVisibilityMarker?

    init(replacementVisible: Bool) {
        let events = log
        host = UIHostingController(rootView: AnyView(
            Color.orange.frame(width: 80, height: 60)
                .onScrollVisibilityChange(threshold: 0.5) { visible in
                    events.values.append(visible)
                }
        ))
        trace = VisibilityTrace(a: a, b: b)
        window.addSubview(a)
        window.addSubview(b)
        for scroll in [a, b] {
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.contentSize = CGSize(width: 120, height: 300)
        }
        a.setContentOffset(.zero, animated: false)
        b.setContentOffset(CGPoint(x: 0, y: replacementVisible ? 0 : 180), animated: false)
        a.addSubview(host.view)
        host.view.frame = CGRect(x: 0, y: 0, width: 80, height: 60)
    }

    func close() { host.view.removeFromSuperview() }

    private func markers(in view: UIView) -> [OwnedVisibilityMarker] {
        let candidate = view as? OwnedVisibilityMarker
        return (candidate.map { [$0] } ?? []) + view.subviews.flatMap { markers(in: $0) }
    }

    private func fraction(_ view: UIView, in scroll: UIScrollView) -> CGFloat {
        let rect = view.convert(view.bounds, to: scroll)
        let overlap = rect.intersection(scroll.bounds)
        guard rect.width > 0, rect.height > 0, !overlap.isNull, !overlap.isEmpty else { return 0 }
        return overlap.width * overlap.height / (rect.width * rect.height)
    }

    private func wait(_ label: String, forceLayout: Bool = false, until ready: () -> Bool) -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + 3
        repeat {
            if forceLayout { host.view.layoutIfNeeded() }
            RunLoop.main.run(until: Date().addingTimeInterval(0.025))
            if ready() { return true }
        } while ProcessInfo.processInfo.systemUptime < end
        print("SCROLL_VISIBILITY_NATIVE_PREREQUISITE_FAILED label=\(label) values=\(log.values) trace=\(trace.events) markerWindow=\(marker?.ownedView.window === window) markerBounds=\(String(describing: marker?.ownedView.bounds)) ABounds=\(a.bounds) BBounds=\(b.bounds)")
        return false
    }

    private func drain() -> Bool {
        var drained = false
        DispatchQueue.main.async { drained = true }
        return wait("drain main queue", until: { drained })
    }

    func mount() -> Bool {
        let ready = wait("owned mounted marker", forceLayout: true) {
            let found = self.markers(in: self.host.view)
            guard found.count == 1, let marker = found.first else { return false }
            self.marker = marker
            return marker.ownedView.window === self.window &&
                marker.ownedView.isDescendant(of: self.a) &&
                self.fraction(marker.ownedView, in: self.a) >= 0.5 && self.log.values == [true]
        }
        return ready && drain()
    }

    // Preserve the same hosted SwiftUI view and native marker in one window.
    // UIKit's ordinary addSubview reparents directly; if it nevertheless
    // sends an off-window detach first, the tested same-turn rematch is not
    // established and the fixture reports prerequisite failure.
    func rematch(replacementVisible: Bool) -> Bool {
        guard mount(), let marker else { return false }
        let view = marker.ownedView
        marker.traceConfiguration(trace)
        // Confirm the transparent trace is actually installed before moving.
        marker.refreshOwnedAttachment()
        guard wait("trace active on A", until: { self.trace.events.contains(.update("A")) }), drain(),
              log.values == [true] else { return false }
        trace.events.removeAll()
        b.addSubview(host.view)
        host.view.frame = CGRect(x: 0, y: 0, width: 80, height: 60)
        // The provider exposes this existing local re-match from layout;
        // explicitly request it for this owned marker, not a system event.
        marker.refreshOwnedAttachment()
        guard wait("real restore and replacement update", until: {
            self.trace.events.contains(.restore("A")) && self.trace.events.contains(.update("B")) &&
                self.trace.events.contains(.queuedTurn("A"))
        }), drain() else { return false }
        let found = markers(in: host.view)
        let geometryVisible = fraction(view, in: b) >= 0.5
        guard found.count == 1, found.first?.ownedView === view, view.window === window,
              view.isDescendant(of: b), host.view.superview === b,
              geometryVisible == replacementVisible,
              let restore = trace.events.firstIndex(of: .restore("A")),
              let update = trace.events.firstIndex(of: .update("B")),
              let boundary = trace.events.firstIndex(of: .queuedTurn("A")),
              restore < update && update < boundary else {
            print("SCROLL_VISIBILITY_NATIVE_PREREQUISITE_FAILED label=not-same-turn-rematch values=\(log.values) trace=\(trace.events) visible=\(geometryVisible) sameMarker=\(found.first?.ownedView === view)")
            return false
        }
        print("SCROLL_VISIBILITY_NATIVE_REMATCH_READY replacement=\(replacementVisible ? "visible" : "invisible") restore=A update=B before_next_turn=true same_marker=true")
        let expected = replacementVisible ? [true] : [true, false]
        guard log.values == expected else {
            print("SCROLL_VISIBILITY_NATIVE_MISMATCH replacement=\(replacementVisible ? "visible" : "invisible") observed=\(log.values) expected=\(expected)")
            return false
        }
        print("SCROLL_VISIBILITY_NATIVE_REMATCH_PASS replacement=\(replacementVisible ? "visible" : "invisible") dedup=true")
        return true
    }

    func trueDeparture() -> Bool {
        guard mount() else { return false }
        host.view.removeFromSuperview()
        guard log.values == [true] else {
            print("SCROLL_VISIBILITY_NATIVE_DEPARTURE_MISMATCH phase=immediate observed=\(log.values)")
            return false
        }
        guard wait("actual detached false", until: { self.log.values.count >= 2 }), drain(),
              log.values == [true, false] else { return false }
        a.addSubview(host.view)
        host.view.frame = CGRect(x: 0, y: 0, width: 80, height: 60)
        guard wait("actual reappearance true", forceLayout: true, until: { self.log.values.count >= 3 }), drain(),
              log.values == [true, false, true] else { return false }
        print("SCROLL_VISIBILITY_NATIVE_DEPARTURE_PASS detach=async reappear=fresh")
        return true
    }
}

@main
struct ScrollVisibilityNativeRematchClient {
    @MainActor
    static func main() {
        let mode = CommandLine.arguments.dropFirst().first ?? "all"
        var passed = true
        if mode == "visible" || mode == "all" {
            let harness = NativeVisibilityHarness(replacementVisible: true)
            if !harness.rematch(replacementVisible: true) { passed = false }
            harness.close()
        }
        if mode == "invisible" || mode == "all" {
            let harness = NativeVisibilityHarness(replacementVisible: false)
            if !harness.rematch(replacementVisible: false) { passed = false }
            harness.close()
        }
        if mode == "detach" || mode == "all" {
            let harness = NativeVisibilityHarness(replacementVisible: true)
            if !harness.trueDeparture() { passed = false }
            harness.close()
        }
        guard ["visible", "invisible", "detach", "all"].contains(mode), passed else {
            print("SCROLL_VISIBILITY_NATIVE_NOT_PASS mode=\(mode)")
            exit(1)
        }
        print("SCROLL_VISIBILITY_NATIVE_COMPLETE mode=\(mode)")
    }
}
