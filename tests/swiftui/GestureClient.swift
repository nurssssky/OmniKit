import SwiftUI
import UIKit

private final class FixtureTouch: UITouch {
    var point = CGPoint.zero
    override func location(in view: UIView?) -> CGPoint {
        view?.convert(point, from: nil) ?? point
    }
}

private final class TestPan: UIPanGestureRecognizer {
    weak var actionTarget: NSObject?
    var selector: Selector?

    override func addTarget(_ target: Any, action: Selector) {
        super.addTarget(target, action: action)
        actionTarget = target as? NSObject
        selector = action
    }

    override func removeTarget(_ target: Any?, action: Selector?) {
        super.removeTarget(target, action: action)
        if target as? NSObject === actionTarget && action == selector {
            actionTarget = nil
            selector = nil
        }
    }

    override func location(in view: UIView?) -> CGPoint {
        let point = CGPoint(x: 116, y: 55)
        return view?.convert(point, from: nil) ?? point
    }

    override func translation(in view: UIView?) -> CGPoint { CGPoint(x: 5, y: 9) }
    override func velocity(in view: UIView?) -> CGPoint { CGPoint(x: 17, y: -8) }

    func sendSample() {
        guard let actionTarget, let selector else { preconditionFailure("Missing gesture action") }
        _ = actionTarget.perform(selector, with: self)
    }
}

private final class GestureLog: NSObject, UIGestureRecognizerDelegate {
    var creations = 0
    var coordinators = 0
    var updates: [Int] = []
    var actions: [Int] = []
    var allow = true
    weak var pan: TestPan?
    weak var coordinator: NSObject?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { allow }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { allow }
}

private struct PanSample: UIGestureRecognizerRepresentable {
    let log: GestureLog
    let revision: Int

    func makeCoordinator(converter: CoordinateSpaceConverter) -> NSObject {
        log.coordinators += 1
        let object = NSObject()
        log.coordinator = object
        return object
    }

    func makeUIGestureRecognizer(context: Context) -> TestPan {
        log.creations += 1
        let gesture = TestPan()
        gesture.delegate = log
        log.pan = gesture
        return gesture
    }

    func updateUIGestureRecognizer(_ recognizer: TestPan, context: Context) {
        precondition(recognizer === log.pan && context.coordinator === log.coordinator)
        log.updates.append(revision)
    }

    func handleUIGestureRecognizerAction(_ recognizer: TestPan, context: Context) {
        precondition(recognizer === log.pan && context.coordinator === log.coordinator)
        let converter = context.converter
        let global = converter.location(in: .global)
        precondition(global == CGPoint(x: 116, y: 55))
        precondition(converter.location(in: .named("row")) == CGPoint(x: 56, y: 15))
        precondition(converter.localLocation == CGPoint(x: 16, y: 15))
        precondition(converter.convert(globalPoint: global, to: .local) == converter.localLocation)
        precondition(converter.localTranslation == CGPoint(x: 5, y: 9))
        precondition(converter.localVelocity == CGPoint(x: 17, y: -8))
        log.actions.append(revision)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyGestures() {
        let log = GestureLog()
        func fixture(_ revision: Int, enabled: Bool = true) -> some View {
            HStack(spacing: 0) {
                Color.red.frame(width: 40, height: 40)
                Color.green.frame(width: 60, height: 40)
                    .gesture(PanSample(log: log, revision: revision))
                    .disabled(!enabled)
            }
            .coordinateSpace(.named("row"))
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 220, height: 120))
        let host = UIHostingController(rootView: fixture(1))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        }
        flush()
        let pan = log.pan!
        precondition(pan.view != nil && log.updates.last == 1)
        let touch = FixtureTouch()
        touch.point = CGPoint(x: 80, y: 55)
        precondition(pan.delegate?.gestureRecognizer?(pan, shouldReceive: touch) == false)
        touch.point = CGPoint(x: 116, y: 55)
        precondition(pan.delegate?.gestureRecognizer?(pan, shouldReceive: touch) == true)
        log.allow = false
        precondition(pan.delegate?.gestureRecognizer?(pan, shouldReceive: touch) == false)
        precondition(pan.delegate?.gestureRecognizerShouldBegin?(pan) == false)
        log.allow = true
        pan.sendSample()
        host.rootView = fixture(2)
        flush()
        precondition(log.updates.last == 2 && pan === log.pan)
        pan.sendSample()
        host.rootView = fixture(3, enabled: false)
        flush()
        precondition(pan.view == nil && pan.actionTarget == nil && pan.delegate === log)
        host.rootView = fixture(4)
        flush()
        precondition(log.creations == 1 && log.coordinators == 1 && pan.view != nil)
        pan.sendSample()
        precondition(log.actions == [1, 2, 4])
        host.view.removeFromSuperview()
        flush()
        precondition(pan.view == nil && pan.actionTarget == nil && pan.delegate === log)
        print("SWIFTUI_GESTURES_PASS actions=1,2,4 coordinator=1 scoped=true delegate=restored local=16,15 named=56,15")

        var magnify = MagnifyGesture(minimumScaleDelta: 0.02)
        precondition(magnify.minimumScaleDelta == 0.02)
        magnify.minimumScaleDelta = 0.03
        precondition(magnify.minimumScaleDelta == 0.03)
        let sample = Color.orange.frame(width: 27, height: 19)
        let withGestures = sample
            .gesture(magnify.onChanged { _ = $0.magnification }, name: "zoom")
            .highPriorityGesture(TapGesture(), name: "tap", isEnabled: false)
            .simultaneousGesture(DragGesture(coordinateSpace: .scrollView(axis: .horizontal)), name: "drag")
        let applied = ImageRenderer(content: withGestures).uiImage!
        precondition(applied.pngData() == ImageRenderer(content: sample).uiImage!.pngData())
        print("SWIFTUI_MAGNIFY_PASS delta=0.03 masks=3 pixels=equal")
    }
}
