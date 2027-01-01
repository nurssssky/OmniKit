import SwiftUI

public struct SubviewsCollection: RandomAccessCollection, View {
    let children: _VariadicView.Children

    public var startIndex: Int { children.startIndex }
    public var endIndex: Int { children.endIndex }
    public func index(before i: Int) -> Int { children.index(before: i) }
    public func index(after i: Int) -> Int { children.index(after: i) }

    public subscript(index: Int) -> Subview { Subview(child: children[index]) }
    public subscript(bounds: Range<Int>) -> SubviewsCollectionSlice {
        SubviewsCollectionSlice(children: children[bounds])
    }

    public typealias Body = Never
    public var body: Never { return preconditionFailure("Primitive subview content has no body") }

    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _VariadicView.Children._makeViewList(view: view[\.children], inputs: inputs)
    }

    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? {
        _VariadicView.Children._viewListCount(inputs: inputs)
    }
}

public struct SubviewsCollectionSlice: RandomAccessCollection, View {
    let children: Slice<_VariadicView.Children>

    public var startIndex: Int { children.startIndex }
    public var endIndex: Int { children.endIndex }

    public subscript(index: Int) -> Subview { Subview(child: children[index]) }
    public subscript(bounds: Range<Int>) -> Self { Self(children: children[bounds]) }

    public var body: some View {
        ForEach(self) { child in child }
    }
}
