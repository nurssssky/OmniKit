// Host routing oracle, not a Core Graphics implementation: each path retains
// its leaf/operation, operand order, rect and fill rule without performing it.
@_exported import CoreGraphics

public struct ProposedViewSize {
    public init() {}
}
public struct AnimatablePair<A, B> {
    public var first: A
    public var second: B
    public init(_ first: A, _ second: B) {
        self.first = first
        self.second = second
    }
}
public protocol Shape {
    associatedtype AnimatableData
    var animatableData: AnimatableData { get set }
    func path(in rect: CGRect) -> Path
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}
public struct Path {
    public typealias Trace = CGPath.Trace
    public let cgPath: CGPath
    public var trace: Trace { cgPath.trace }
    public init() { self.init(CGPath(.empty)) }
    public init(_ cgPath: CGPath) { self.cgPath = cgPath }
    public init(_ trace: Trace) { self.init(CGPath(trace)) }
}
