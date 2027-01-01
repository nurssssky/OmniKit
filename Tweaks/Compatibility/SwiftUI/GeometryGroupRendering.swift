import SwiftUI

// Both effects are frozen and have no stored properties. Interpret the
// graph as a legacy grouping primitive and use its native modifier dispatch.
// The SDK client module preserves the opaque graph inputs and outputs.
private func render<M: ViewModifier>(
    _ modifier: _GraphValue<M>, _ inputs: _ViewInputs, _ body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
) -> _ViewOutputs {
    M._makeView(modifier: modifier, inputs: inputs, body: body)
}

private func render<M: ViewModifier>(
    _ modifier: _GraphValue<M>, _ inputs: _ViewListInputs, _ body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
) -> _ViewListOutputs {
    M._makeViewList(modifier: modifier, inputs: inputs, body: body)
}

@_silgen_name("omnikit_makeGeometryGroup")
public func makeGeometryGroup(
    modifier: _GraphValue<_CompositingGroupEffect>, inputs: _ViewInputs,
    body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
) -> _ViewOutputs {
    render(modifier, inputs, body)
}

@_silgen_name("omnikit_makeGeometryGroupList")
public func makeGeometryGroupList(
    modifier: _GraphValue<_CompositingGroupEffect>, inputs: _ViewListInputs,
    body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
) -> _ViewListOutputs {
    render(modifier, inputs, body)
}
