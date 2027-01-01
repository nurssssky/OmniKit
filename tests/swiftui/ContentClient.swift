import SwiftUI
import UIKit

extension SwiftUIClient {
    @MainActor
    static func verifyUnavailableContent() {
        var calls: [Int] = []
        func part(_ index: Int, _ color: Color) -> some View {
            calls.append(index)
            return color.frame(width: 11, height: 7)
        }
        let custom = ContentUnavailableView {
            part(1, .red)
        } description: {
            part(2, .green)
        } actions: {
            part(3, .blue)
        }
        func image<V: View>(_ view: V) -> Data {
            let frame = view.frame(width: 312, height: 198)
            return ImageRenderer(content: frame).uiImage!.pngData()!
        }
        let rendered = image(custom)
        precondition(calls == [1, 2, 3])
        let reference = VStack(spacing: 8) {
            Color.red.frame(width: 11, height: 7)
            Color.green.frame(width: 11, height: 7)
            Color.blue.frame(width: 11, height: 7)
        }
        precondition(rendered == image(reference))
        let search = image(ContentUnavailableView.search)
        precondition(search == image(ContentUnavailableView.search(text: "")))
        precondition(search != image(ContentUnavailableView.search(text: "Orion")))
        let title = String("Offline")
        let described = ContentUnavailableView("Offline", systemImage: "wifi.slash", description: Text("Retry"))
        let plain = ContentUnavailableView(title, systemImage: "wifi.slash")
        precondition(image(described) != image(plain))
        let named = ContentUnavailableView(title, image: "MissingImage")
        let keyed = ContentUnavailableView("Offline", image: "MissingImage")
        precondition(image(named) == image(keyed))
        print("SWIFTUI_CONTENT_PASS builders=1,2,3 pixels=equal search=distinct description=visible")
    }

    @MainActor
    static func verifyConditionalAccessibility() {
        // The offscreen host has no active assistive technology. Check values
        // in SwiftUI's own attachment without relying on private field names.
        func properties<T>(_ value: ModifiedContent<T, AccessibilityAttachmentModifier>) -> String {
            var result = ""
            dump(value.modifier, to: &result, maxDepth: 14, maxItems: 240)
            return result
        }
        let base = Color.mint.frame(width: 16, height: 11)
        let one = base.accessibilityLabel(Text(verbatim: "FirstLabel"), isEnabled: true)
            .accessibilityValue(Text(verbatim: "FirstValue"), isEnabled: true)
            .accessibilityIdentifier("FirstID", isEnabled: true)
            .accessibilityHint(Text(verbatim: "FirstHint"), isEnabled: true)
            .accessibilityInputLabels([Text(verbatim: "FirstAlias")], isEnabled: true)
            .accessibilityRespondsToUserInteraction(true, isEnabled: true)
            .accessibilityActivationPoint(.trailing, isEnabled: true)
            .accessibilityHidden(false, isEnabled: true)
        let two = one.accessibilityLabel(Text(verbatim: "IgnoredLabel"), isEnabled: false)
            .accessibilityValue(Text(verbatim: "IgnoredValue"), isEnabled: false)
            .accessibilityIdentifier("IgnoredID", isEnabled: false)
            .accessibilityHint(Text(verbatim: "IgnoredHint"), isEnabled: false)
            .accessibilityInputLabels([Text(verbatim: "IgnoredAlias")], isEnabled: false)
            .accessibilityHidden(true, isEnabled: false)
            .accessibilityRespondsToUserInteraction(false, isEnabled: false)
            .accessibilityActivationPoint(CGPoint(x: 2, y: 3), isEnabled: false)
        let stored = properties(two)
        precondition(!stored.contains("Ignored"))
        for key in ["FirstID", "FirstLabel", "FirstHint", "FirstValue", "FirstAlias"] {
            precondition(stored.contains(key), "Missing attachment \(key)")
        }
        let string = String("OmniString")
        let direct = [
            base.accessibilityLabel(string, isEnabled: false),
            base.accessibilityLabel("Disabled", isEnabled: false),
            base.accessibilityHint(Text("Disabled"), isEnabled: false),
            base.accessibilityHint(string, isEnabled: false),
            base.accessibilityHint("Disabled", isEnabled: false),
            base.accessibilityValue(Text("Disabled"), isEnabled: false),
            base.accessibilityValue("Disabled", isEnabled: false),
            base.accessibilityValue(string, isEnabled: false),
            base.accessibilityIdentifier("Disabled", isEnabled: false),
            base.accessibilityHidden(true, isEnabled: false),
            base.accessibilityInputLabels([Text("Disabled")], isEnabled: false),
            base.accessibilityInputLabels(["Disabled"], isEnabled: false),
            base.accessibilityInputLabels([string], isEnabled: false),
            base.accessibilityActivationPoint(.center, isEnabled: false),
            base.accessibilityActivationPoint(CGPoint.zero, isEnabled: false),
            base.accessibilityRespondsToUserInteraction(true, isEnabled: false)
        ]
        for item in direct {
            let stored = properties(item)
            precondition(!stored.contains("Disabled") && !stored.contains(string))
        }
        let strings = base.accessibilityIdentifier("Keep", isEnabled: true)
            .accessibilityLabel(string, isEnabled: true)
            .accessibilityHint(string, isEnabled: true)
            .accessibilityValue(string, isEnabled: true)
            .accessibilityInputLabels([string], isEnabled: true)
        let keys = base.accessibilityIdentifier("Keep", isEnabled: true)
            .accessibilityLabel("KeyLabel", isEnabled: true)
            .accessibilityHint("KeyHint", isEnabled: true)
            .accessibilityValue("KeyValue", isEnabled: true)
            .accessibilityInputLabels(["KeyInput"], isEnabled: true)
        precondition(properties(strings).contains(string) && properties(keys).contains("KeyLabel"))
        let label = base.accessibilityLabel { _ in Text("Title") }
        let group = base.accessibilityLabel { original in HStack { original; Text("Extra") } }
        let expected = ImageRenderer(content: base).uiImage!.pngData()
        precondition(ImageRenderer(content: label).uiImage?.pngData() == expected)
        precondition(ImageRenderer(content: group).uiImage?.pngData() == expected)
        print("SWIFTUI_ACCESSIBILITY_PASS preserved=5 disabled=16 labelPixels=equal")
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyMirroring() {
        let mark = Path(CGRect(x: 1, y: 1, width: 6, height: 4))
            .foregroundColor(.red)
            .frame(width: 20, height: 8)
        func pixels<V: View>(_ view: V, _ direction: LayoutDirection) -> Data {
            ImageRenderer(content: view.environment(\.layoutDirection, direction)).uiImage!.pngData()!
        }
        precondition(LayoutDirectionBehavior.mirrors == .mirrors(in: .rightToLeft))
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let normal = pixels(mark, direction)
            let reversed = pixels(mark.scaleEffect(x: -1, y: 1), direction)
            precondition(normal != reversed)
            precondition(pixels(mark.layoutDirectionBehavior(.fixed), direction) == normal)
            precondition(pixels(mark.layoutDirectionBehavior(.mirrors(in: direction)), direction) == reversed)
            let auto = pixels(mark.layoutDirectionBehavior(.mirrors), direction)
            precondition(auto == (direction == .rightToLeft ? reversed : normal))
        }
        print("SWIFTUI_DIRECTION_PASS fixed=stable explicit=mirrored automatic=rtl")
    }
}
