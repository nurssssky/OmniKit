import SwiftUI

private struct SubviewTransform<Result: View>: _VariadicView.MultiViewRoot {
    let transform: (SubviewsCollection) -> Result

    func body(children: _VariadicView.Children) -> Result {
        transform(SubviewsCollection(children: children))
    }
}

public struct GroupElementsOfContent<Subviews: View, Content: View>: View {
    let subviews: Subviews
    let content: (SubviewsCollection) -> Content

    public var body: some View {
        _VariadicView.Tree(SubviewTransform(transform: content)) { subviews }
    }
}

public extension Group {
    init<Base: View, Result: View>(
        subviews view: Base, @ViewBuilder transform: @escaping (SubviewsCollection) -> Result
    ) where Content == GroupElementsOfContent<Base, Result> {
        self.init { GroupElementsOfContent(subviews: view, content: transform) }
    }
}
