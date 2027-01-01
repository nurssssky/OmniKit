import SwiftUI
import UIKit

@frozen
public struct PlaceholderTextShapeStyle: ShapeStyle {
    public init() {}

    public func _apply(to shape: inout _ShapeStyle_Shape) {
        Color(uiColor: UIColor.placeholderText)._apply(to: &shape)
    }
}
