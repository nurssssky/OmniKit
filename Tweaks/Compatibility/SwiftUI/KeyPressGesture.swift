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
        var handler: KeyPressGesture?

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
            event.type == .presses
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            guard let key = press.key, let value = KeyPress(key, phase: .down) else { return false }
            return handler?.matches(value) == true
        }

        private func deliver(_ presses: Set<UIPress>, phase: KeyPress.Phases) -> Bool {
            guard let handler, handler.phases.contains(phase), isEnabled, view?.window != nil else { return false }
            var accepted = false
            for press in presses {
                guard let input = press.key, let value = KeyPress(input, phase: phase), handler.matches(value) else {
                    continue
                }
                if handler.action(value) == .handled { accepted = true }
            }
            return accepted
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            if deliver(presses, phase: .down) { state = state == .possible ? .began : .changed }
        }

        override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            if deliver(presses, phase: .repeat) { state = state == .possible ? .began : .changed }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            let handled = deliver(presses, phase: .up)
            state = handled || state != .possible ? .ended : .failed
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            state = state == .possible ? .failed : .cancelled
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
