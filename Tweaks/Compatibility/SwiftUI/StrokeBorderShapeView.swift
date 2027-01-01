import SwiftUI

@frozen
public struct StrokeBorderShapeView<Content: InsettableShape, Style: ShapeStyle, Background: View>: StoredShapeView {
    public typealias Body = Never
    public typealias ViewType = ModifiedContent<_ShapeView<_StrokedShape<Content.InsetShape>, Style>, _BackgroundModifier<Background>>
    public var shape: Content
    public var view: ViewType

    public var style: Style {
        get { view.content.style }
        set { view.content.style = newValue }
    }

    public var strokeStyle: StrokeStyle {
        get { view.content.shape.style }
        set { view.content.shape.style = newValue }
    }

    public var background: Background {
        get { view.modifier.background }
        set { view.modifier.background = newValue }
    }

    public static var viewPath: KeyPath<Self, ViewType> { \.view }
}
