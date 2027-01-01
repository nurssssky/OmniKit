import SwiftUI

public protocol ShapeView<Content>: View {
    associatedtype Content: Shape
    var shape: Content { get }
}

extension _ShapeView: ShapeView {}

// All three frozen wrappers are initialized in the importing application.
// Forward their stored native views without invoking a Body == Never getter.
public protocol StoredShapeView: ShapeView where Body == Never {
    associatedtype ViewType: View
    static var viewPath: KeyPath<Self, ViewType> { get }
}

public extension StoredShapeView {
    var body: Never { preconditionFailure("Primitive shape content has no body") }

    static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        ViewType._makeView(view: view[viewPath], inputs: inputs)
    }

    static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        ViewType._makeViewList(view: view[viewPath], inputs: inputs)
    }

    static func _viewListCount(inputs: _ViewListCountInputs) -> Int? {
        ViewType._viewListCount(inputs: inputs)
    }
}
