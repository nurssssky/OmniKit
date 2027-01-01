import SwiftUI
import UIKit

// The modern SDK's @frozen wrapper contains a single strong reference. Its
// builder takes another branch on iOS 16, so also call the initializer here.
private struct DirectToolbar {
    let storage: AnyObject

    @_silgen_name("$s7SwiftUI33LimitedAvailabilityToolbarContentV7erasingACx_tcAA0eF0RzlufC")
    static func erase<C: ToolbarContent>(_ content: __owned C) -> DirectToolbar
}

private struct ToolbarFixture: ToolbarContent {
    let token: NSObject
    var body: some ToolbarContent { ToolbarItem { Text("Fixture") } }
}

// The SDK 16 conformances deliberately have no iOS 17 requirement records.
// Call only the new default implementations against those conformances.
extension UIViewRepresentable {
    @_silgen_name("$s7SwiftUI19UIViewRepresentablePAAE14_layoutOptionsyAA013_PlatformViewd6LayoutF0V0C4TypeQzFZ")
    static func options(_ provider: UIViewType) -> _PlatformViewRepresentableLayoutOptions
}

extension UIViewControllerRepresentable {
    @_silgen_name("$s7SwiftUI29UIViewControllerRepresentablePAAE14_layoutOptionsyAA013_PlatformViewe6LayoutG0V0cD4TypeQzFZ")
    static func options(_ provider: UIViewControllerType) -> _PlatformViewRepresentableLayoutOptions
}

extension Layout {
    @_silgen_name("$s7SwiftUI6LayoutPAAE05_makeC4View4root6inputs4bodyAA01_E7OutputsVAA11_GraphValueVyxG_AA01_E6InputsVAA01_e4ListI0VAA01_J0V_ANtXEtFZ")
    static func makeLayoutView(
        root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs
    ) -> _ViewOutputs
}

private struct LabelHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UILabel { UILabel() }
    func updateUIView(_ uiView: UILabel, context: Context) {}
}

private struct ControllerHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

private struct TestRoot<L: Layout>: _VariadicView.UnaryViewRoot {
    typealias Body = Never
    let layout: L

    static func _makeView(
        root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs
    ) -> _ViewOutputs {
        L.makeLayoutView(root: root[\.layout], inputs: inputs, body: body)
    }
}

@main
struct LayoutClient {
    @inline(never)
    private static func makeToolbar(observe: (NSObject) -> Void) -> DirectToolbar {
        let item = ToolbarFixture(token: NSObject())
        observe(item.token)
        return DirectToolbar.erase(item)
    }

    @MainActor
    private static func renderToolbar<T: CustomizableToolbarContent>(_ type: T.Type, _ erased: DirectToolbar) {
        precondition(T.Body.self == Never.self)
        let toolbar = unsafeBitCast(erased, to: T.self)
        let view = Color.red.frame(width: 11, height: 7).toolbar { toolbar }
        precondition(ImageRenderer(content: view).uiImage?.size == CGSize(width: 11, height: 7))
    }

    @MainActor
    static func main() {
        precondition(checkStaticWitnesses())
        weak var held: NSObject?
        do {
            let erased = makeToolbar { held = $0 }
            precondition(held != nil)
            let type = unsafeBitCast(toolbarType()!, to: Any.Type.self)
            guard let toolbar = type as? any CustomizableToolbarContent.Type else {
                preconditionFailure("Missing toolbar conformance")
            }
            renderToolbar(toolbar, erased)
            withExtendedLifetime(erased) {}
        }
        precondition(held == nil)
        print("SWIFTUI_WITNESSES_PASS toolbar=2 geometry=1 double=1 lifetime=ok")

        precondition(LabelHost.options(UILabel()).rawValue == 0)
        precondition(ControllerHost.options(UIViewController()).rawValue == 0)
        let layout = HStackLayout(spacing: 3)
        let content = {
            TupleView((Color.red.frame(width: 11, height: 7), Color.blue.frame(width: 17, height: 13)))
        }
        let reference = ImageRenderer(content: layout { content() }).uiImage
        let actual = ImageRenderer(content: _VariadicView.Tree(TestRoot(layout: layout)) { content() }).uiImage
        precondition(reference?.size == CGSize(width: 31, height: 13))
        precondition(actual?.size == reference?.size)
        precondition(actual?.pngData() == reference?.pngData() && reference?.pngData() != nil)
        print("SWIFTUI_LAYOUT_PASS view=0 controller=0 hstack=31x13 pixels=equal")
    }
}
