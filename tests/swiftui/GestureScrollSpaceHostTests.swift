import Foundation

// Only the UIKit data read by GestureSpace is represented. This exercises the
// production ancestor selection, not UIKit layout or recognizer delivery.
enum Axis: Hashable { case horizontal, vertical }
enum CoordinateSpace {
    case local, global, named(AnyHashable)
    var isGlobal: Bool { if case .global = self { return true }; return false }
}
class UIView { weak var superview: UIView? }
class UIGestureRecognizer {}
struct Insets {
    var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
}
final class UIScrollView: UIView {
    var bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
    var contentSize = CGSize(width: 100, height: 100)
    var adjustedContentInset = Insets()
    var alwaysBounceHorizontal = false
    var alwaysBounceVertical = false
}

@main
struct GestureScrollSpaceHostTests {
    @MainActor static func main() {
        let marker = UIView(), wrapper = UIView(), inner = UIScrollView(), outer = UIScrollView()
        marker.superview = wrapper; wrapper.superview = inner; inner.superview = outer
        let space = GestureSpace()
        space.marker = marker
        outer.contentSize = CGSize(width: 200, height: 200)
        var cases = 0, failed = 0
        func expect(_ actual: UIView?, _ expected: UIView?, _ label: String) {
            cases += 1
            if actual !== expected { failed += 1; print("FAILED: \(label)") }
        }
        let h = CoordinateSpace.named(AnyHashable(ScrollViewCoordinateSpaceToken(axis: .horizontal)))
        let v = CoordinateSpace.named(AnyHashable(ScrollViewCoordinateSpaceToken(axis: .vertical)))
        let any = CoordinateSpace.named(AnyHashable(ScrollViewCoordinateSpaceToken(axis: nil)))
        expect(space.view(for: h), outer, "equal width")
        expect(space.view(for: v), outer, "equal height")
        expect(space.view(for: any), inner, "unqualified innermost")
        inner.adjustedContentInset.left = 1
        expect(space.view(for: h), inner, "leading inset")
        expect(space.view(for: v), outer, "leading inset independent of vertical")
        inner.contentSize = CGSize(width: 90, height: 95)
        inner.adjustedContentInset = Insets(top: 2, left: 3, bottom: 3, right: 7)
        expect(space.view(for: h), outer, "horizontal exact fit")
        expect(space.view(for: v), outer, "vertical exact fit")
        inner.adjustedContentInset.right = 7.5; inner.adjustedContentInset.bottom = 3.5
        expect(space.view(for: h), inner, "asymmetric horizontal range")
        expect(space.view(for: v), inner, "asymmetric vertical range")
        inner.contentSize = CGSize(width: 104, height: 104)
        inner.adjustedContentInset = Insets(top: -3, left: -1, bottom: -3, right: -3)
        expect(space.view(for: h), outer, "negative inset cancels horizontal range")
        expect(space.view(for: v), outer, "negative inset cancels vertical range")
        inner.alwaysBounceHorizontal = true; inner.alwaysBounceVertical = true
        expect(space.view(for: h), inner, "horizontal bounce override")
        expect(space.view(for: v), inner, "vertical bounce override")
        inner.alwaysBounceHorizontal = false; inner.alwaysBounceVertical = false
        outer.contentSize = .zero
        expect(space.view(for: v), marker, "unchanged unmatched fallback")
        expect(space.view(for: .global), nil, "global")
        expect(space.view(for: .local), marker, "local")
        let named = GestureSpace(), other = UIView()
        named.marker = other; space.names["item"] = named
        expect(space.view(for: .named("item")), other, "independent named space")
        guard failed == 0 else { print("GESTURE_SCROLL_SPACE_FAIL \(failed)/\(cases)"); exit(1) }
        print("GESTURE_SCROLL_SPACE_PASS cases=\(cases)")
    }
}
