import SwiftUI

public struct Subview: View, Identifiable {
    public struct ID: Hashable {
        fileprivate let base: AnyHashable

        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.base == rhs.base }
        public func hash(into hasher: inout Hasher) { hasher.combine(base) }
    }

    let child: _VariadicView.Children.Element

    public var id: ID { ID(base: child.id) }
    public var containerValues: ContainerValues { child[ContainerValuesTrait.self] }

    public typealias Body = Never
    public var body: Never { return preconditionFailure("Primitive subview content has no body") }

    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        _VariadicView.Children.Element._makeView(view: view[\.child], inputs: inputs)
    }

    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        // The concrete Element exposes only _makeView. A direct list call
        // picks View's body-based default instead of the primitive witness.
        func render<Child: View>(_ value: _GraphValue<Child>) -> _ViewListOutputs {
            Child._makeViewList(view: value, inputs: inputs)
        }
        return render(view[\.child])
    }

    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}
