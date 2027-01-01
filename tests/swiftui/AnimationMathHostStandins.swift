// Test-only scalar and vector API stand-ins, sufficient for compiling the
// actual OmniKit pure keyframe implementation on a Linux host. No SwiftUI
// renderer, keyframe or spring implementation is reproduced here.
@_exported import Foundation

public protocol VectorArithmetic: AdditiveArithmetic {
    mutating func scale(by rhs: Double)
    var magnitudeSquared: Double { get }
}

public protocol Animatable {
    associatedtype AnimatableData: VectorArithmetic
    var animatableData: AnimatableData { get set }
}

extension Double: VectorArithmetic, Animatable {
    public mutating func scale(by rhs: Double) { self *= rhs }
    public var magnitudeSquared: Double { self * self }
    public var animatableData: Double {
        get { self }
        set { self = newValue }
    }
}

public struct UnitPoint {
    public let x: Double
    public let y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct Animation {
    public static func timingCurve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double,
                                   duration: TimeInterval) -> Animation {
        Animation()
    }
}
