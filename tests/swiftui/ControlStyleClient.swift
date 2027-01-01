import SwiftUI
import UIKit

private final class HoverCount {
    var calls = 0
}

private struct SampleHover: CustomHoverEffect {
    let count: HoverCount

    func body(content: Content) -> some CustomHoverEffect {
        count.calls += 1
        return LiftHoverEffect()
    }
}

private struct SampleEditorStyle: TextEditorStyle {
    func makeBody(configuration: Configuration) -> some View {
        PlainTextEditorStyle().makeBody(configuration: configuration)
            .padding(.horizontal, 8)
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyControlStyles() {
        let count = HoverCount()
        let hover = SampleHover(count: count)
        let sample = Color.orange.frame(width: 19, height: 23)
        func render<V: View>(_ view: V) -> Data {
            ImageRenderer(content: view).uiImage!.pngData()!
        }
        let reference = render(sample)
        precondition(reference == render(sample.hoverEffect(hover, isEnabled: false)))
        precondition(count.calls == 0)
        precondition(reference == render(sample.hoverEffect(hover, isEnabled: true)))
        precondition(count.calls > 0)
        let calls = count.calls
        let lifted = HoverEffect(hover)
        precondition(count.calls == calls + 1)
        precondition(reference == render(sample.hoverEffect(lifted)))
        precondition(reference == render(sample.hoverEffect(.automatic, isEnabled: true)))
        precondition(reference == render(sample.hoverEffect(.highlight, isEnabled: true)))
        precondition(reference == render(sample.hoverEffect(.lift, isEnabled: true)))

        let palette = ControlGroup {
            Color.red.frame(width: 14, height: 20)
            Color.blue.frame(width: 23, height: 15)
        }.controlGroupStyle(.palette)
        let expected = HStack(spacing: 8) {
            Color.red.frame(width: 14, height: 20)
            Color.blue.frame(width: 23, height: 15)
        }
        precondition(render(palette) == render(expected))

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 220, height: 300))
        let host = UIHostingController(rootView: VStack(spacing: 0) {
            TextEditor(text: .constant("plain")).textEditorStyle(.plain)
            TextEditor(text: .constant("custom")).textEditorStyle(SampleEditorStyle())
            TextEditor(text: .constant("default")).textEditorStyle(.automatic)
            TextEditor(text: .constant("system")).scrollContentBackground(.hidden)
        })
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        func editors(_ view: UIView) -> [UITextView] {
            if let editor = view as? UITextView { return [editor] }
            return view.subviews.flatMap(editors)
        }
        runFrames { editors(host.view).count == 4 }
        let fields = Dictionary(uniqueKeysWithValues: editors(host.view).map { ($0.text ?? "", $0) })
        let native = fields["system"]!
        let plain = fields["plain"]!
        let custom = fields["custom"]!
        precondition(fields["default"] != nil && native.bounds.width > 0)
        precondition(plain.backgroundColor == native.backgroundColor && custom.backgroundColor == native.backgroundColor)
        precondition(plain.bounds.width == native.bounds.width && custom.bounds.width == native.bounds.width - 16)
        host.view.removeFromSuperview()
        print("SWIFTUI_CONTROL_STYLES_PASS editors=4 inset=16 palette=pixels hover=custom,automatic,highlight,lift disabled=skipped")
    }
}
