import SwiftUI
import OmniKitShapeProvider

private struct Leaf<Tag>: Shape {
    var animatableData: Int

    func path(in rect: CGRect) -> Path { Path(.leaf(animatableData, rect)) }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: animatableData, height: animatableData)
    }
}

@main
private enum ShapeOperationsHostClient {
    static func main() {
        let rect = CGRect(x: -3, y: 8, width: 31, height: 7)
        let a = Leaf<Int>(animatableData: 17)
        let b = Leaf<UInt8>(animatableData: 9)
        let left = Path.Trace.leaf(17, rect)
        let right = Path.Trace.leaf(9, rect)
        var cases = 0

        func check<S: Shape>(_ shape: S, _ name: String, _ evenOdd: Bool) {
            precondition(shape.path(in: rect).trace == .operation(name, left, right, evenOdd))
            cases += 1
        }
        check(a.union(b), "union", false)
        check(a.intersection(b), "intersection", false)
        check(a.subtracting(b), "subtracting", false)
        check(a.symmetricDifference(b), "symmetricDifference", false)
        check(a.lineIntersection(b), "lineIntersection", false)
        check(a.lineSubtraction(b), "lineSubtraction", false)
        for fill in [true, false] {
            check(a.union(b, eoFill: fill), "union", fill)
            check(a.intersection(b, eoFill: fill), "intersection", fill)
            check(a.subtracting(b, eoFill: fill), "subtracting", fill)
            check(a.symmetricDifference(b, eoFill: fill), "symmetricDifference", fill)
            check(a.lineIntersection(b, eoFill: fill), "lineIntersection", fill)
            check(a.lineSubtraction(b, eoFill: fill), "lineSubtraction", fill)
        }
        let chain = a.union(b).subtracting(a.lineIntersection(b, eoFill: true), eoFill: true)
        precondition(chain.path(in: rect).trace == .operation(
            "subtracting", .operation("union", left, right, false),
            .operation("lineIntersection", left, right, true), true))
        print("SHAPE_OPERATIONS_SOURCE_PASS factories=6 routed=\(cases) nested=1")
    }
}
