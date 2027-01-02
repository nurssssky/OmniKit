// Route recording only. The real boolean geometry is delegated to the iOS
// Core Graphics implementation and is not emulated here.
@_exported import Foundation

public enum CGPathFillRule {
    case evenOdd, winding
}
public struct CGPath {
    public indirect enum Trace: Equatable {
        case empty
        case leaf(Int, CGRect)
        case operation(String, Trace, Trace, Bool)
    }
    public var trace: Trace
    public init(_ trace: Trace) { self.trace = trace }

    private func record(_ op: String, _ other: CGPath, _ eoFill: Bool) -> CGPath {
        CGPath(.operation(op, trace, other.trace, eoFill))
    }
    public func __normalized(eoFill: Bool) -> CGPath? { self }
    public func __intersection(other: CGPath, eoFill: Bool) -> CGPath? { record("intersection", other, eoFill) }
    public func __union(other: CGPath, eoFill: Bool) -> CGPath? { record("union", other, eoFill) }
    public func __subtracting(other: CGPath, eoFill: Bool) -> CGPath? { record("subtracting", other, eoFill) }
    public func symmetricDifference(_ other: CGPath, using rule: CGPathFillRule) -> CGPath {
        record("symmetricDifference", other, rule == .evenOdd)
    }
    public func lineIntersection(_ other: CGPath, using rule: CGPathFillRule) -> CGPath {
        record("lineIntersection", other, rule == .evenOdd)
    }
    public func lineSubtracting(_ other: CGPath, using rule: CGPathFillRule) -> CGPath {
        record("lineSubtraction", other, rule == .evenOdd)
    }
}
