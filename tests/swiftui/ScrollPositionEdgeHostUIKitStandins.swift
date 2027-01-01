// Owned geometry stand-ins only; setContentOffset records provider requests.
// Actual omniOffsetLimits math is extracted verbatim from original source.
@_exported import Foundation

public enum UIUserInterfaceLayoutDirection { case leftToRight, rightToLeft }
public struct UIEdgeInsets: Equatable {
    public var top: CGFloat
    public var left: CGFloat
    public var bottom: CGFloat
    public var right: CGFloat
    public init(top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) {
        self.top = top; self.left = left; self.bottom = bottom; self.right = right
    }
    public static let zero = Self(top: 0, left: 0, bottom: 0, right: 0)
}
public class UIView { public init() {} }
public final class UIScrollView: UIView {
    public var contentSize: CGSize = .zero
    public var bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
    public var adjustedContentInset: UIEdgeInsets = .zero
    public var contentOffset: CGPoint {
        get { bounds.origin }
        set { bounds.origin = newValue }
    }
    public var effectiveUserInterfaceLayoutDirection: UIUserInterfaceLayoutDirection = .leftToRight
    public var isDragging = false
    public var isDecelerating = false
    public private(set) var offsets: [CGPoint] = []
    public func setContentOffset(_ offset: CGPoint, animated: Bool) {
        contentOffset = offset
        offsets.append(offset)
    }
}
