#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct PlaceholderContentView<Value>: View {
    public typealias Body = Never
    public var body: Never { return preconditionFailure("Primitive placeholder content has no body") }
    private let storage: AnyView

    init<V: View>(_ view: V) {
        storage = AnyView(view)
    }

    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        AnyView._makeView(view: view[\.storage], inputs: inputs)
    }

    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        AnyView._makeViewList(view: view[\.storage], inputs: inputs)
    }

    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { nil }
}
