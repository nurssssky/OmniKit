import SwiftUI
import UIKit

@inline(never)
private func outline<V: ShapeView>(_ view: V, in rect: CGRect) -> Path {
    view.shape.path(in: rect)
}

extension SwiftUIClient {
    @MainActor
    static func verifyShapeViews() {
        let rect = CGRect(x: 0, y: 0, width: 40, height: 24)
        func pixels<V: View>(_ view: V) -> Data {
            ImageRenderer(content: view.frame(width: 40, height: 24)).uiImage!.pngData()!
        }
        let base = Rectangle().fill(Color.red)
        let filled = base.fill(Color.blue)
        let stroked = filled.stroke(Color.green, lineWidth: 4)
        let inset = filled.strokeBorder(Color.green, lineWidth: 4)
        precondition(outline(base, in: rect).boundingRect == rect)
        precondition(outline(filled, in: rect).boundingRect == rect)
        precondition(outline(stroked, in: rect).boundingRect == rect)
        precondition(outline(inset, in: rect).boundingRect == rect)
        let blue = Rectangle().fill(Color.blue)
        precondition(pixels(filled) == pixels(blue))
        let outlineView = Rectangle().stroke(style: StrokeStyle(lineWidth: 4)).fill(Color.green)
        let insetView = Rectangle().inset(by: 2).stroke(style: StrokeStyle(lineWidth: 4)).fill(Color.green)
        precondition(pixels(stroked) == pixels(outlineView.background(blue)))
        precondition(pixels(inset) == pixels(insetView.background(blue)))
        precondition(pixels(inset) != pixels(stroked))
        let placeholder = Rectangle().fill(.placeholder)
        precondition(pixels(placeholder) == pixels(Rectangle().fill(Color(uiColor: .placeholderText))))
        let button: ButtonBorderShape = .buttonBorder
        let border = button.path(in: rect)
        precondition(border.contains(CGPoint(x: 20, y: 12)) && !border.contains(.zero))
        let capsule = ButtonBorderShape.capsule
        precondition(pixels(capsule.fill(Color.green)) == pixels(Capsule().fill(Color.green)))
        let custom = ButtonBorderShape.roundedRectangle(radius: 3)
        let rounded = RoundedRectangle(cornerRadius: 3, style: .continuous)
        precondition(pixels(custom.fill(Color.green)) == pixels(rounded.fill(Color.green)))
        print("SWIFTUI_SHAPEVIEW_PASS fill=equal stroke=equal border=equal placeholder=system capsule=equal")
    }

    @MainActor
    static func verifyShapeOperations() {
        let rect = CGRect(x: 0, y: 0, width: 20, height: 12)
        let left = Rectangle()
        let right = Rectangle().offset(x: 10, y: 0)
        let a = left.path(in: rect)
        let b = right.path(in: rect)
        func verify<S: Shape>(_ shape: S, expected: Path, line: UInt = #line) {
            let path = shape.path(in: rect)
            precondition(path.boundingRect == expected.boundingRect, line: line)
            for x in stride(from: 1, through: 29, by: 2) {
                let point = CGPoint(x: x, y: 6)
                precondition(path.contains(point) == expected.contains(point), line: line)
            }
        }
        verify(left.subtracting(right), expected: a.subtracting(b))
        verify(left.union(right), expected: a.union(b))
        verify(left.intersection(right), expected: a.intersection(b))
        let xor = a.symmetricDifference(b, eoFill: true)
        precondition(!xor.contains(CGPoint(x: 15, y: 6)) && xor.contains(CGPoint(x: 25, y: 6)))
        verify(left.symmetricDifference(right, eoFill: true), expected: xor)
        let inside = a.lineIntersection(b)
        let outside = a.lineSubtraction(b)
        // Core Graphics clips the line at a numerically computed intersection.
        // Check the whole split independently of Shape's forwarding to Path.
        let tolerance: CGFloat = 0.000001
        let inner = inside.boundingRect
        let outer = outside.boundingRect
        precondition(abs(inner.minX - b.boundingRect.minX) < tolerance)
        precondition(abs(outer.maxX - inner.minX) < tolerance)
        precondition(inner.maxX == rect.maxX && outer.minX == rect.minX)
        precondition(inner.minY == rect.minY && outer.minY == rect.minY)
        precondition(inner.maxY == rect.maxY && outer.maxY == rect.maxY)
        verify(left.lineIntersection(right), expected: inside)
        verify(left.lineSubtraction(right), expected: outside)
        print("SWIFTUI_SHAPES_PASS operations=6 samples=90 lineSplit=10")
    }
}
