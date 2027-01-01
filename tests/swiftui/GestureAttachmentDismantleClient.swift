import SwiftUI
import UIKit

// A source-linked owned UIKit hierarchy; no synthesized input events.
// Directly invoke only the target installed on this test's recognizer to
// exercise a retained callback after temporary or permanent teardown.
private final class OwnedPan: UIPanGestureRecognizer {
    weak var installedTarget: NSObject?
    var installedAction: Selector?
    var installations = 0

    override func addTarget(_ target: Any, action: Selector) {
        super.addTarget(target, action: action)
        installedTarget = target as? NSObject
        installedAction = action
        installations += 1
    }

    override func removeTarget(_ target: Any?, action: Selector?) {
        super.removeTarget(target, action: action)
        if target as? NSObject === installedTarget && action == installedAction {
            installedTarget = nil
            installedAction = nil
        }
    }

    func callOwnedTarget() {
        guard let installedTarget, let installedAction else {
            preconditionFailure("No owner callback")
        }
        _ = installedTarget.perform(installedAction, with: self)
    }
}

private final class OwnerLog: NSObject, UIGestureRecognizerDelegate {
    var creates = 0
    var coordinators = 0
    var updates: [Int] = []
    var actions: [Int] = []
    var beginQueries = 0
    var shouldBegin = true
    weak var pan: OwnedPan?
    weak var coordinator: NSObject?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        beginQueries += 1
        return shouldBegin
    }
}

private struct OwnerProbe: UIGestureRecognizerRepresentable {
    let log: OwnerLog
    let revision: Int

    func makeCoordinator(converter: CoordinateSpaceConverter) -> NSObject {
        log.coordinators += 1
        let coordinator = NSObject()
        log.coordinator = coordinator
        return coordinator
    }

    func makeUIGestureRecognizer(context: Context) -> OwnedPan {
        log.creates += 1
        let pan = OwnedPan()
        pan.delegate = log
        log.pan = pan
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: OwnedPan, context: Context) {
        precondition(recognizer === log.pan && context.coordinator === log.coordinator)
        log.updates.append(revision)
    }

    func handleUIGestureRecognizerAction(_ recognizer: OwnedPan, context: Context) {
        precondition(recognizer === log.pan && context.coordinator === log.coordinator)
        log.actions.append(revision)
    }
}

@main
struct GestureAttachmentDismantleClient {
    @MainActor
    static func main() {
        typealias Attachment = GestureAttachment<OwnerProbe>
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 240, height: 160))
        let hostA = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 160))
        let hostB = UIView(frame: CGRect(x: 120, y: 0, width: 120, height: 160))
        let wrapperA = UIView(frame: hostA.bounds)
        let wrapperB = UIView(frame: hostB.bounds)
        window.addSubview(hostA)
        window.addSubview(hostB)
        hostA.addSubview(wrapperA)
        hostB.addSubview(wrapperB)
        let log = OwnerLog()
        let enabled = EnvironmentValues()
        var disabled = enabled
        disabled.isEnabled = false
        let marker = Attachment.Marker(OwnerProbe(log: log, revision: 1), environment: enabled)
        marker.frame = wrapperA.bounds
        wrapperA.addSubview(marker)
        let pan = log.pan!
        let originalCoordinator = log.coordinator!
        precondition(pan.view === hostA && pan.delegate === marker)
        precondition(pan.installedTarget === marker && pan.installations == 1)
        precondition(marker.gestureRecognizerShouldBegin(pan))
        log.shouldBegin = false
        precondition(!marker.gestureRecognizerShouldBegin(pan) && log.beginQueries == 2)
        log.shouldBegin = true
        pan.callOwnedTarget()
        marker.update(OwnerProbe(log: log, revision: 2), environment: enabled)
        precondition(log.updates == [2] && log.coordinator === originalCoordinator)
        precondition(pan.installations == 1)
        pan.callOwnedTarget()

        // A callback belongs to this marker's recognizer on its actual host,
        // never to an unrelated recognizer or the old owner after reparenting.
        let unrelated = UIPanGestureRecognizer()
        let beforeForeignQuery = log.beginQueries
        precondition(!marker.gestureRecognizerShouldBegin(unrelated))
        hostB.addGestureRecognizer(pan)
        precondition(pan.view === hostB && marker.superview === wrapperA)
        pan.callOwnedTarget()
        precondition(!marker.gestureRecognizerShouldBegin(pan))
        precondition(log.beginQueries == beforeForeignQuery && log.actions == [1, 2])
        marker.update(OwnerProbe(log: log, revision: 2), environment: enabled)
        precondition(pan.view === hostA && pan.installations == 2)

        // Capture the installed, owner-specific callback. A stale call after
        // target removal must not execute even while the marker has a window.
        let savedTarget = pan.installedTarget!
        let savedAction = pan.installedAction!
        func callOldTarget() { _ = savedTarget.perform(savedAction, with: pan) }
        let queryCount = log.beginQueries
        marker.update(OwnerProbe(log: log, revision: 3), environment: disabled)
        precondition(pan.view == nil && pan.delegate === log && pan.installedTarget == nil)
        callOldTarget()
        precondition(!marker.gestureRecognizerShouldBegin(pan) && log.beginQueries == queryCount)
        precondition(log.actions == [1, 2])
        marker.update(OwnerProbe(log: log, revision: 4), environment: enabled)
        precondition(pan.view === hostA && pan.delegate === marker && pan.installations == 3)
        pan.callOwnedTarget()

        // Temporary off-window migration must preserve recognizer and coordinator.
        hostA.removeFromSuperview()
        precondition(pan.view == nil && pan.installedTarget == nil && pan.delegate === log)
        callOldTarget()
        precondition(log.actions == [1, 2, 4])
        window.addSubview(hostA)
        precondition(pan.view === hostA && pan.delegate === marker && pan.installations == 4)
        precondition(log.creates == 1 && log.coordinators == 1)
        pan.callOwnedTarget()

        marker.removeFromSuperview()
        wrapperB.addSubview(marker)
        precondition(pan.view === hostB && pan.delegate === marker && pan.installations == 5)
        precondition(!(hostA.gestureRecognizers ?? []).contains { $0 === pan })
        pan.callOwnedTarget()
        let expectedActions = [1, 2, 4, 4, 4]
        precondition(log.actions == expectedActions)

        // Public representable teardown is terminal even if UIKit subsequently
        // moves the same retained marker or a delayed update reaches it.
        Attachment.dismantleUIView(marker, coordinator: ())
        precondition(marker.window === window && pan.view == nil)
        precondition(pan.delegate === log && pan.installedTarget == nil)
        callOldTarget()
        precondition(log.actions == expectedActions, "Disposed owner invoked stale action")
        precondition(!marker.gestureRecognizerShouldBegin(pan), "Disposed owner accepted begin")
        precondition(log.beginQueries == queryCount)
        marker.update(OwnerProbe(log: log, revision: 5), environment: enabled)
        precondition(log.updates == [2, 2, 3, 4])
        marker.removeFromSuperview()
        wrapperA.addSubview(marker)
        precondition(pan.view == nil && pan.installedTarget == nil && pan.delegate === log)
        precondition(pan.installations == 5)
        Attachment.dismantleUIView(marker, coordinator: ())
        callOldTarget()
        precondition(log.actions == expectedActions)

        // A genuinely new marker still creates/attaches independently.
        let newMarker = Attachment.Marker(OwnerProbe(log: log, revision: 6), environment: enabled)
        newMarker.frame = wrapperB.bounds
        wrapperB.addSubview(newMarker)
        let newPan = log.pan!
        precondition(newPan !== pan && newPan.view === hostB && newPan.delegate === newMarker)
        precondition(log.creates == 2 && log.coordinators == 2 && log.coordinator !== originalCoordinator)
        newPan.callOwnedTarget()
        precondition(log.actions == expectedActions + [6])
        Attachment.dismantleUIView(newMarker, coordinator: ())
        print("GESTURE_ATTACHMENT_DISMANTLE_PASS temporary=reattached terminal=disposed delegate=restored foreign=ignored stale=ignored distinct=created")
    }
}
