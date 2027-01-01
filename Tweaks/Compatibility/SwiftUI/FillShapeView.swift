import SwiftUI

@frozen
public struct FillShapeView<Content: Shape, Style: ShapeStyle, Background: View>: StoredShapeView {
    public typealias Body = Never
    public typealias ViewType = ModifiedContent<_ShapeView<Content, Style>, _BackgroundModifier<Background>>
    public var view: ViewType
    public static var viewPath: KeyPath<Self, ViewType> { \.view }

    public var shape: Content {
        get { view.content.shape }
        set { view.content.shape = newValue }
    }
}
