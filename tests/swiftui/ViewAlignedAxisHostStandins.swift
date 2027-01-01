// Test-only shape for the actual production scroll behavior's pure geometry.
// This supplies no settling algorithm, UIKit scroll view or renderer.
@_exported import Foundation

public enum Axis {
    case horizontal, vertical
    public struct Set: OptionSet {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let horizontal = Self(rawValue: 1)
        public static let vertical = Self(rawValue: 2)
    }
}

public enum UserInterfaceSizeClass { case compact, regular }
public enum LayoutDirection { case leftToRight, rightToLeft }

public struct EnvironmentValues {
    public var horizontalSizeClass: UserInterfaceSizeClass?
    public var verticalSizeClass: UserInterfaceSizeClass?
    public var layoutDirection: LayoutDirection = .leftToRight
    public init() {}
}

public struct UnitPoint: Equatable {
    public let x: CGFloat
    public let y: CGFloat
    public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }
    public static let topLeading = Self(x: 0, y: 0)
    public static let center = Self(x: 0.5, y: 0.5)
}

public struct CGVector: Equatable {
    public let dx: CGFloat
    public let dy: CGFloat
    public init(dx: CGFloat, dy: CGFloat) { self.dx = dx; self.dy = dy }
    public static let zero = Self(dx: 0, dy: 0)
}

public struct _GraphValue<Value> {}
public struct _ViewInputs {}
