import SwiftUI
import UIKit

// The marker is transparent to hit testing. SwiftUI 16 puts each marker
// in its own wrapper next to the rendered content. Install on their common
// parent and filter input to the bounds of this particular marker.
struct GestureAttachment<R: UIGestureRecognizerRepresentable>: UIViewRepresentable {
    let representable: R

    func makeUIView(context: Context) -> Marker {
        Marker(representable, environment: context.environment)
    }

    func updateUIView(_ marker: Marker, context: Context) {
        marker.update(representable, environment: context.environment)
    }

    static func dismantleUIView(_ marker: Marker, coordinator: ()) {
        marker.dismantle()
    }

    final class Marker: UIView, UIGestureRecognizerDelegate {
        private var value: R
        private let context: R.Context
        private let recognizer: R.UIGestureRecognizerType
        private weak var clientDelegate: UIGestureRecognizerDelegate?
        private var enabled: Bool
        private var hasSwiftUIFocus: Bool
        private var isDismantled = false

        init(_ value: R, environment: EnvironmentValues) {
            self.value = value
            enabled = environment.isEnabled
            hasSwiftUIFocus = environment.isFocused
            let space = GestureSpace()
            space.names = environment.gestureSpaces
            let converter = R.CoordinateSpaceConverter(space: space)
            let coordinator = value.makeCoordinator(converter: converter)
            context = R.Context(coordinator: coordinator, converter: converter)
            recognizer = value.makeUIGestureRecognizer(context: context)
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
            space.marker = self
            space.recognizer = recognizer
        }

        required init?(coder: NSCoder) { nil }

        func update(_ representable: R, environment: EnvironmentValues) {
            guard !isDismantled else { return }
            value = representable
            enabled = environment.isEnabled
            hasSwiftUIFocus = environment.isFocused
            context.converter.space.names = environment.gestureSpaces
            value.updateUIGestureRecognizer(recognizer, context: context)
            attach()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            attach()
        }

        private func attach() {
            // UIKit may still deliver move callbacks after SwiftUI has torn
            // down this marker. Disposal is permanent; off-window removal
            // and disabling remain reversible.
            guard !isDismantled else { return }
            guard window != nil, let host = superview?.superview, !(host is UIWindow), enabled else {
                detach()
                return
            }
            if recognizer.delegate !== self {
                clientDelegate = recognizer.delegate
                recognizer.delegate = self
            }
            guard recognizer.view !== host else { return }
            recognizer.removeTarget(self, action: #selector(performAction))
            recognizer.addTarget(self, action: #selector(performAction))
            host.addGestureRecognizer(recognizer)
        }

        func dismantle() {
            guard !isDismantled else { return }
            isDismantled = true
            detach()
        }

        private func detach() {
            recognizer.removeTarget(self, action: #selector(performAction))
            recognizer.view?.removeGestureRecognizer(recognizer)
            if recognizer.delegate === self { recognizer.delegate = clientDelegate }
        }

        private func ownsActiveAttachment(_ candidate: UIGestureRecognizer) -> Bool {
            guard !isDismantled, enabled, window != nil, recognizer.isEnabled,
                  candidate === recognizer, let host = superview?.superview,
                  !(host is UIWindow) else { return false }
            return recognizer.view === host
        }

        @objc private func performAction() {
            guard ownsActiveAttachment(recognizer) else { return }
            value.handleUIGestureRecognizerAction(recognizer, context: context)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer), !isHidden, alpha > 0.01,
                  bounds.contains(touch.location(in: self)) else { return false }
            return clientDelegate?.gestureRecognizer?(gestureRecognizer, shouldReceive: touch) ?? true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer), !isHidden, alpha > 0.01,
                  let view = press.responder as? UIView, let host = gestureRecognizer.view else { return false }
            if view === host {
                guard hasSwiftUIFocus else { return false }
            } else {
                guard view.isDescendant(of: host), bounds.intersects(view.convert(view.bounds, to: self)) else {
                    return false
                }
            }
            return clientDelegate?.gestureRecognizer?(gestureRecognizer, shouldReceive: press) ?? true
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer) else { return false }
            return clientDelegate?.gestureRecognizerShouldBegin?(gestureRecognizer) ?? true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer) else { return false }
            return clientDelegate?.gestureRecognizer?(gestureRecognizer, shouldReceive: event) ?? true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer) else { return false }
            return clientDelegate?.gestureRecognizer?(gestureRecognizer, shouldRecognizeSimultaneouslyWith: other) ?? false
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer) else { return false }
            return clientDelegate?.gestureRecognizer?(gestureRecognizer, shouldRequireFailureOf: other) ?? false
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard ownsActiveAttachment(gestureRecognizer) else { return false }
            return clientDelegate?.gestureRecognizer?(gestureRecognizer, shouldBeRequiredToFailBy: other) ?? false
        }
    }
}
