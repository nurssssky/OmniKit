import SwiftUI
import UIKit.UIGestureRecognizerSubclass

private final class SampleKey: UIKey {
    var code: UIKeyboardHIDUsage = .keyboardA
    override var keyCode: UIKeyboardHIDUsage { code }
    override var characters: String { code == .keyboardA ? "A" : "" }
    override var charactersIgnoringModifiers: String { code == .keyboardA ? "a" : "" }
    override var modifierFlags: UIKeyModifierFlags { [.shift, .command] }
}

private final class SamplePress: UIPress {
    let sample = SampleKey()
    weak var owner: UIView?
    override var key: UIKey? { sample }
    override var responder: UIResponder? { owner }
}

extension SwiftUIClient {
    @MainActor
    static func verifyKeyPresses() {
        let a: KeyEquivalent = "a"
        precondition(a == KeyEquivalent("a") && a != .upArrow && .upArrow != KeyEquivalent.downArrow)
        let keys: Set<KeyEquivalent> = [a, .return, .upArrow, KeyEquivalent("a")]
        precondition(keys.count == 3 && keys.contains(.upArrow))
        precondition(KeyPress.Phases.all == [.down, .repeat, .up])
        precondition(KeyPress.Result.handled != .ignored)
        var calls: [Int] = []
        var phases: [KeyPress.Phases] = []
        func fixture(_ revision: Int, enabled: Bool = true) -> some View {
            HStack(spacing: 0) {
                TextField("First", text: .constant("a")).frame(width: 50, height: 40)
                TextField("Last", text: .constant("b")).frame(width: 50, height: 40)
                    .onKeyPress(a, phases: .all) { value in
                        precondition(value.key == a && value.characters == "A")
                        precondition(value.modifiers == [.shift, .command])
                        phases.append(value.phase)
                        calls.append(revision)
                        return .handled
                    }
                    .onKeyPress(.upArrow) { calls.append(10); return .handled }
                    .onKeyPress(keys: keys, phases: .up) { _ in calls.append(20); return .ignored }
                    .onKeyPress(characters: .uppercaseLetters, phases: .down) { _ in calls.append(30); return .ignored }
                    .onKeyPress(phases: .up) { _ in calls.append(40); return .ignored }
                    .disabled(!enabled)
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 120))
        let host = UIHostingController(rootView: fixture(1))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            runFrames(for: 0.06)
        }
        flush()
        func recognizers(_ view: UIView) -> [UIGestureRecognizer] {
            (view.gestureRecognizers ?? []).filter { $0.name == "OmniKit.onKeyPress" }
                + view.subviews.flatMap(recognizers)
        }
        let handlers = recognizers(host.view)
        precondition(handlers.count == 5)
        func fields(_ view: UIView) -> [UITextField] {
            if let field = view as? UITextField { return [field] }
            return view.subviews.flatMap(fields)
        }
        let controls = fields(host.view)
        let target = controls.first { $0.text == "b" }!
        let neighbor = controls.first { $0.text == "a" }!
        precondition(handlers.allSatisfy { target.isDescendant(of: $0.view!) })
        let press = SamplePress()
        let event = UIPressesEvent()
        press.owner = neighbor
        func accepts(_ recognizer: UIGestureRecognizer) -> Bool {
            recognizer.delegate?.gestureRecognizer?(recognizer, shouldReceive: press) == true
        }
        precondition(handlers.filter(accepts).isEmpty)
        press.owner = handlers[0].view
        precondition(handlers.filter(accepts).isEmpty)
        press.owner = target
        func send() {
            for recognizer in handlers.filter(accepts) {
                recognizer.pressesBegan([press], with: event)
                recognizer.pressesChanged([press], with: event)
                recognizer.pressesEnded([press], with: event)
            }
        }
        precondition(handlers.filter(accepts).count == 4)
        send()
        precondition(phases == [.down, .repeat, .up] && calls.sorted() == [1, 1, 1, 20, 30, 40])
        host.rootView = fixture(2)
        flush()
        calls.removeAll()
        send()
        precondition(calls.sorted() == [2, 2, 2, 20, 30, 40])
        calls.removeAll()
        press.sample.code = .keyboardUpArrow
        send()
        precondition(calls.sorted() == [10, 10, 20, 40])
        host.rootView = fixture(3, enabled: false)
        flush()
        precondition(handlers.allSatisfy { $0.view == nil })
        host.rootView = fixture(4)
        flush()
        precondition(recognizers(host.view).count == 5)
        host.view.removeFromSuperview()
        precondition(handlers.allSatisfy { $0.view == nil })
        print("SWIFTUI_KEYS_PASS phases=3 handlers=5 modifiers=2 filtered=true updated=true detached=true")
    }
}
