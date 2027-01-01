import SwiftUI

public extension Layout {
    static func _makeLayoutView(
        root: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: (_Graph, _ViewInputs) -> _ViewListOutputs
    ) -> _ViewOutputs {
        // The iOS 16.5 interface defines _LayoutRoot<L> as a frozen wrapper
        // containing just L. Preserve the graph attribute and its lifetime
        // while reinterpreting the type of its single, offset-zero field.
        let wrapped = unsafeBitCast(root, to: _GraphValue<_LayoutRoot<Self>>.self)
        return _LayoutRoot<Self>._makeView(root: wrapped, inputs: inputs, body: body)
    }
}
