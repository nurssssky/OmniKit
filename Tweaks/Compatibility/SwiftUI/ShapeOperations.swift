import SwiftUI

// Shape operations are inlined in the newer SDK. Each frozen type stores
// the two operands followed by the fill rule, in that exact order. The
// memberwise initializers must be available to serialized factory bodies.
// Keep path forwarding transparent: a specialized client may otherwise call
// a concrete wrapper's path method, which is not a public package export.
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

    @_alwaysEmitIntoClient
    internal init(lhs: T, rhs: U, eoFill: Bool) {
        self.lhs = lhs
        self.rhs = rhs
        self.eoFill = eoFill
    }

    @_transparent
    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).intersection(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeUnion<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(lhs: T, rhs: U, eoFill: Bool) {
        self.lhs = lhs
        self.rhs = rhs
        self.eoFill = eoFill
    }

    @_transparent
    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).union(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeSubtraction<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(lhs: T, rhs: U, eoFill: Bool) {
        self.lhs = lhs
        self.rhs = rhs
        self.eoFill = eoFill
    }

    @_transparent
    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).subtracting(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeSymmetricDifference<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(lhs: T, rhs: U, eoFill: Bool) {
        self.lhs = lhs
        self.rhs = rhs
        self.eoFill = eoFill
    }

    @_transparent
    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).symmetricDifference(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeLineIntersection<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(lhs: T, rhs: U, eoFill: Bool) {
        self.lhs = lhs
        self.rhs = rhs
        self.eoFill = eoFill
    }

    @_transparent
    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).lineIntersection(rhs.path(in: rect), eoFill: eoFill)
    }
}

@frozen
public struct _ShapeLineSubtraction<T: Shape, U: Shape>: BinaryShape {
    public var lhs: T
    public var rhs: U
    public var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(lhs: T, rhs: U, eoFill: Bool) {
        self.lhs = lhs
        self.rhs = rhs
        self.eoFill = eoFill
    }

    @_transparent
    public func path(in rect: CGRect) -> Path {
        lhs.path(in: rect).lineSubtraction(rhs.path(in: rect), eoFill: eoFill)
    }
}

// The six iOS 17 Shape operations construct existing frozen wrappers in the
// client. Do not introduce a provider function for a source-only convenience.
public extension Shape {
    @_alwaysEmitIntoClient
    func intersection<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeIntersection(lhs: self, rhs: other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    func union<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeUnion(lhs: self, rhs: other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    func subtracting<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeSubtraction(lhs: self, rhs: other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    func symmetricDifference<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeSymmetricDifference(lhs: self, rhs: other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    func lineIntersection<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeLineIntersection(lhs: self, rhs: other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    func lineSubtraction<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeLineSubtraction(lhs: self, rhs: other, eoFill: eoFill)
    }
}
