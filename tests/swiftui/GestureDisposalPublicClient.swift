import SwiftUI
import UIKit

// Only the target installed on this owned test recognizer is invoked.
// No UITouch/UIPress creation, system event dispatch or injection.
private final class PublicDisposalPan: UIPanGestureRecognizer {
    weak var ownerTarget: NSObject?
    var ownerAction: Selector?
    var installations = 0

    override func addTarget(_ target: Any, action: Selector) {
        super.addTarget(target, action: action)
        ownerTarget = target as? NSObject
        ownerAction = action
        installations += 1
    }

    override func removeTarget(_ target: Any?, action: Selector?) {
        super.removeTarget(target, action: action)
        if target as? NSObject === ownerTarget && action == ownerAction {
            ownerTarget = nil
            ownerAction = nil
        }
    }

    func invokeOwnTarget() {
        guard let ownerTarget, let ownerAction else {
            preconditionFailure("Missing owned recognizer target")
        }
        _ = ownerTarget.perform(ownerAction, with: self)
    }
}

private final class PublicDisposalLog: NSObject, UIGestureRecognizerDelegate {
    var creations = 0
    var coordinators = 0
    var actions: [Int] = []
    weak var pan: PublicDisposalPan?
    weak var coordinator: NSObject?
}

private struct PublicDisposalProbe: UIGestureRecognizerRepresentable {
    let log: PublicDisposalLog
    let revision: Int

    func makeCoordinator(converter: CoordinateSpaceConverter) -> NSObject {
        log.coordinators += 1
        let coordinator = NSObject()
        log.coordinator = coordinator
        return coordinator
    }

    func makeUIGestureRecognizer(context: Context) -> PublicDisposalPan {
        log.creations += 1
        let pan = PublicDisposalPan()
        pan.delegate = log
        log.pan = pan
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: PublicDisposalPan, context: Context) {
        precondition(recognizer === log.pan && context.coordinator === log.coordinator)
        log.actions.append(revision)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyGestureDisposalPublic() {
        let log = PublicDisposalLog()
        func fixture(_ revision: Int) -> AnyView {
            AnyView(Color.green.frame(width: 75, height: 45)
                .gesture(PublicDisposalProbe(log: log, revision: revision)))
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 140))
        let host = UIHostingController(rootView: fixture(1))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        defer { host.view.removeFromSuperview() }
        func wait(_ label: String, until ready: () -> Bool) {
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            while !ready() && ProcessInfo.processInfo.systemUptime < deadline {
                host.view.setNeedsLayout()
                host.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            precondition(ready(), "Public gesture disposal did not settle: \(label)")
        }

        wait("initial mounted owner") {
            log.pan?.view != nil && log.pan?.ownerTarget != nil && log.coordinator != nil
        }
        let oldPan = log.pan!
        let originalCoordinator = log.coordinator!
        let savedTarget = oldPan.ownerTarget!
        let savedAction = oldPan.ownerAction!
        // Obtain the owner through the public UIKit target actually installed
        // on this test's own recognizer, not an internal provider type.
        guard let retainedMarker = savedTarget as? UIView else {
            preconditionFailure("Expected installed backport view target")
        }
        precondition(log.creations == 1 && log.coordinators == 1)
        precondition(oldPan.installations == 1 && retainedMarker.window === window)
        oldPan.invokeOwnTarget()
        precondition(log.actions == [1])

        // Drive real SwiftUI removal/dismantling via the public View tree,
        // keeping a strong reference to its old UIKit target.
        host.rootView = AnyView(Color.clear.frame(width: 75, height: 45))
        wait("public modifier removed") {
            oldPan.view == nil && oldPan.ownerTarget == nil &&
                retainedMarker.window == nil && oldPan.delegate === log
        }
        precondition(host.view.window === window, "Host was not removed")
        _ = savedTarget.perform(savedAction, with: oldPan)
        precondition(log.actions == [1])

        // UIKit can move a retained, already dismantled marker later. This
        // owned spare hierarchy deliberately has the provider's expected
        // two-level host/wrapper geometry, but no private type/direct call.
        let spareHost = UIView(frame: CGRect(x: 180, y: 0, width: 60, height: 60))
        let spareWrapper = UIView(frame: spareHost.bounds)
        spareHost.addSubview(spareWrapper)
        window.addSubview(spareHost)
        defer { spareHost.removeFromSuperview() }
        spareWrapper.addSubview(retainedMarker)
        precondition(retainedMarker.window === window && retainedMarker.superview === spareWrapper)
        precondition(oldPan.view == nil && oldPan.ownerTarget == nil &&
                     oldPan.delegate === log && oldPan.installations == 1,
                     "Terminally dismantled owner reattached to a new host")
        _ = savedTarget.perform(savedAction, with: oldPan)
        precondition(log.actions == [1], "Dismantled owned callback was invoked")

        // A newly inserted public modifier must create its own recognizer,
        // coordinator and current handler; old retained callback stays inert.
        host.rootView = fixture(2)
        wait("replacement modifier") {
            log.creations == 2 && log.pan != nil && log.pan !== oldPan &&
                log.pan?.view != nil && log.pan?.ownerTarget != nil
        }
        let fresh = log.pan!
        precondition(log.coordinators == 2 && log.coordinator !== originalCoordinator)
        precondition(fresh.ownerTarget !== savedTarget && oldPan.view == nil)
        _ = savedTarget.perform(savedAction, with: oldPan)
        precondition(log.actions == [1])
        fresh.invokeOwnTarget()
        precondition(log.actions == [1, 2])
        host.rootView = AnyView(Color.clear.frame(width: 75, height: 45))
        wait("replacement disposed") { fresh.view == nil && fresh.ownerTarget == nil && fresh.delegate === log }
        retainedMarker.removeFromSuperview()
        print("SWIFTUI_GESTURE_DISPOSAL_PUBLIC_PASS modifier=removed stale=inert reparent=detached recreated=distinct delegate=restored")
    }
}
