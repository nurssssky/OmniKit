#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

@frozen
public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Background: View>: StoredShapeView {
    public typealias Body = Never
    public typealias ViewType = ModifiedContent<_ShapeView<_StrokedShape<Content>, Style>, _BackgroundModifier<Background>>
    public var view: ViewType

    public var shape: Content {
        get { view.content.shape.shape }
        set { view.content.shape.shape = newValue }
    }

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
