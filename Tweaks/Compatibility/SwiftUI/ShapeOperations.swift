import SwiftUI

// Shape operations are inlined in the newer SDK. Each frozen type stores
// the two operands followed by the fill rule, in that exact order.
public protocol BinaryShape: Shape where AnimatableData == AnimatablePair<Left.AnimatableData, Right.AnimatableData> {
    associatedtype Left: Shape
    associatedtype Right: Shape
    var lhs: Left { get set }
    var rhs: Right { get set }
}

public extension BinaryShape {
    var animatableData: AnimatableData {
        get { .init(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(proposal)
    }
}

@frozen
public struct _ShapeIntersection<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).intersection(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeUnion<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).union(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeSubtraction<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).subtracting(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeSymmetricDifference<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).symmetricDifference(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeLineIntersection<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).lineIntersection(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeLineSubtraction<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).lineSubtraction(rhs.path(in: rect), eoFill: eoFill)
    }
}
