import SwiftUI
import UIKit.UIGestureRecognizerSubclass

private struct KeyPressGesture: UIGestureRecognizerRepresentable {
    let phases: KeyPress.Phases
    let matches: (KeyPress) -> Bool
    let action: (KeyPress) -> KeyPress.Result

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let recognizer = Recognizer()
        recognizer.name = "OmniKit.onKeyPress"
        recognizer.delegate = recognizer
        recognizer.allowedTouchTypes = []
        recognizer.cancelsTouchesInView = false
        recognizer.handler = self
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {
        recognizer.handler = self
    }

    // GestureAttachment scopes presses to the SwiftUI view that owns the
    // modifier. Leave unrelated presses and all touches to UIKit.
    final class Recognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var handler: KeyPressGesture? {
            didSet { handlerRevision &+= 1 }
        }
        private var handlerRevision: UInt = 0
        private var sessionGeneration: UInt = 0
        // HID usage identifies the physical keyboard key even when
        // modifier characters change or UIKit wraps it in a new event.
        private var session = KeyPressSequence<UIKeyboardHIDUsage>()

        private var recognizing: Bool { state == .began || state == .changed }

        override func reset() {
            session.reset()
            sessionGeneration &+= 1
            super.reset()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
            event.type == .presses
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            guard let key = press.key, let value = KeyPress(key, phase: .down) else { return false }
            return handler?.matches(value) == true
        }

        private func keyCodes(in presses: Set<UIPress>) -> Set<UIKeyboardHIDUsage> {
            Set(presses.compactMap { $0.key?.keyCode })
        }

        private func tracked(_ presses: Set<UIPress>) -> Set<UIPress> {
            Set(presses.filter { press in
                guard let code = press.key?.keyCode else { return false }
                return session.contains(code)
            })
        }

        private func matching(_ presses: Set<UIPress>) -> Set<UIPress> {
            Set(presses.filter { press in
                guard let key = press.key, let value = KeyPress(key, phase: .down) else { return false }
                return handler?.matches(value) == true
            })
        }

        private func deliver(_ presses: Set<UIPress>, phase: KeyPress.Phases) -> Bool {
            guard let handler, handler.phases.contains(phase), isEnabled,
                  let host = view, host.window != nil else { return false }
            let revision = handlerRevision
            let generation = sessionGeneration
            var accepted = false
            for press in presses {
                // A handler can synchronously replace or detach its view.
                // Do not invoke a stale closure for another key in the set.
                guard isEnabled, view === host, host.window != nil,
                      handlerRevision == revision, sessionGeneration == generation else { break }
                guard let input = press.key, let value = KeyPress(input, phase: phase), handler.matches(value) else {
                    continue
                }
                if handler.action(value) == .handled { accepted = true }
            }
            return accepted
        }

        private func apply(_ transition: KeyPressTransition, generation: UInt) {
            guard sessionGeneration == generation, isEnabled, view?.window != nil,
                  state == .possible || recognizing else { return }
            switch transition {
            case .unchanged: break
            case .began: state = .began
            case .changed: state = .changed
            case .ended: state = .ended
            case .failed: state = .failed
            case .cancelled: state = .cancelled
            }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            guard isEnabled, view?.window != nil else { return }
            let admitted = matching(presses)
            // Track even if only release or repeat phases are requested.
            session.begin(keyCodes(in: admitted))
            let generation = sessionGeneration
            let handled = deliver(admitted, phase: .down)
            guard sessionGeneration == generation else { return }
            apply(session.activity(handled: handled, recognizing: recognizing), generation: generation)
        }

        override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            let generation = sessionGeneration
            let handled = deliver(tracked(presses), phase: .repeat)
            guard sessionGeneration == generation else { return }
            apply(session.activity(handled: handled, recognizing: recognizing), generation: generation)
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            let generation = sessionGeneration
            let admitted = tracked(presses)
            let handled = deliver(admitted, phase: .up)
            guard sessionGeneration == generation else { return }
            let transition = session.end(keyCodes(in: admitted), handled: handled, recognizing: recognizing)
            apply(transition, generation: generation)
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            let generation = sessionGeneration
            let transition = session.cancel(keyCodes(in: presses), recognizing: recognizing)
            apply(transition, generation: generation)
        }
    }
}

public extension View {
    func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View {
        onKeyPress(key, phases: [.down, .repeat]) { _ in action() }
    }

    func onKeyPress(_ key: KeyEquivalent, phases: KeyPress.Phases,
                    action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        gesture(KeyPressGesture(phases: phases, matches: { $0.key == key }, action: action))
    }

    func onKeyPress(keys: Set<KeyEquivalent>, phases: KeyPress.Phases = [.down, .repeat],
                    action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        gesture(KeyPressGesture(phases: phases, matches: { keys.contains($0.key) }, action: action))
    }

    func onKeyPress(characters: CharacterSet, phases: KeyPress.Phases = [.down, .repeat],
                    action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        gesture(KeyPressGesture(phases: phases, matches: { press in
            press.characters.unicodeScalars.contains(where: characters.contains)
        }, action: action))
    }

    func onKeyPress(phases: KeyPress.Phases = [.down, .repeat],
                    action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        gesture(KeyPressGesture(phases: phases, matches: { _ in true }, action: action))
    }
}
