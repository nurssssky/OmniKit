#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

@frozen
public struct _GeometryGroupEffect: Equatable, ViewModifier {
    @inlinable
    public init() {}

    public typealias Body = Never

    @_silgen_name("omnikit_makeGeometryGroup")
    public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs

    @_silgen_name("omnikit_makeGeometryGroupList")
    public static func _makeViewList(
        modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs
}
