import Foundation

// Forwarding fixture, independent of the scroll-ancestor test. These
// stand-ins provide distinguishable local/global sample values, not UIKit
// delivery, gestures, SwiftUI rendering, scrolling axes or transforms.
public enum Axis: Hashable { case horizontal, vertical }
public enum CoordinateSpace {
    case local, global, named(AnyHashable)
    public var isGlobal: Bool { if case .global = self { return true }; return false }
}
class UIView {
    weak var superview: UIView?
    var bounds = CGRect(x: 2, y: 3, width: 100, height: 100)
    func convert(_ point: CGPoint, from view: UIView?) -> CGPoint {
        CGPoint(x: point.x - 10, y: point.y - 20)
    }
}
struct Insets {
    var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
}
final class UIScrollView: UIView {
    var contentSize = CGSize.zero
    var adjustedContentInset = Insets()
    var alwaysBounceHorizontal = false
    var alwaysBounceVertical = false
}
class UIGestureRecognizer {
    func location(in view: UIView?) -> CGPoint { CGPoint(x: 100, y: 200) }
}
final class UIPanGestureRecognizer: UIGestureRecognizer {
    func velocity(in view: UIView?) -> CGPoint {
        view == nil ? CGPoint(x: 97, y: -11) : CGPoint(x: 7, y: -8)
    }
    func translation(in view: UIView?) -> CGPoint {
        view == nil ? CGPoint(x: -31, y: 42) : CGPoint(x: -3, y: 4)
    }
}

@MainActor
public final class GestureConverterFixture {
    public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter
    private let marker = UIView()
    private var recognizer: UIGestureRecognizer?
    public init(pan: Bool) {
        let space = GestureSpace()
        converter = UIGestureRecognizerRepresentableCoordinateSpaceConverter(space: space)
        recognizer = pan ? UIPanGestureRecognizer() : UIGestureRecognizer()
        space.recognizer = recognizer
        space.marker = marker
    }
    public func releaseRecognizer() { recognizer = nil }
}
