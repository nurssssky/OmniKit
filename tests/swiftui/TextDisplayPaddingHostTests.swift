import Foundation

// Minimal test-only value shapes and translation recorder. No drawing or
// production offset formula is duplicated here.
struct EdgeInsets: Equatable {
    var top: CGFloat = 0
    var leading: CGFloat = 0
    var bottom: CGFloat = 0
    var trailing: CGFloat = 0
}
enum LayoutDirection { case leftToRight, rightToLeft }
struct Renderer { let displayPadding: EdgeInsets }
struct DrawingEnvironment { let layoutDirection: LayoutDirection }
struct DrawingContext {
    let environment: DrawingEnvironment
    private(set) var origin = CGPoint.zero
    mutating func translateBy(x: CGFloat, y: CGFloat) { origin = CGPoint(x: x, y: y) }
}

@main
struct TextDisplayPaddingHostTests {
    static func main() {
        let asymmetric = EdgeInsets(top: 6, leading: 18, bottom: 4, trailing: 2)
        let cases: [(String, EdgeInsets, LayoutDirection, CGFloat)] = [
            ("LTR", asymmetric, .leftToRight, -18),
            ("RTL", asymmetric, .rightToLeft, -2),
            ("LTR reversed", .init(top: 6, leading: 2, bottom: 4, trailing: 18), .leftToRight, -2),
            ("RTL reversed", .init(top: 6, leading: 2, bottom: 4, trailing: 18), .rightToLeft, -18),
            ("LTR symmetric", .init(top: 3, leading: 5, bottom: 7, trailing: 5), .leftToRight, -5),
            ("RTL symmetric", .init(top: 3, leading: 5, bottom: 7, trailing: 5), .rightToLeft, -5),
            ("LTR zero", .init(), .leftToRight, 0),
            ("RTL zero", .init(), .rightToLeft, 0),
            ("RTL fractional", .init(top: 3.25, leading: 7.5, bottom: 4.5, trailing: 0.25), .rightToLeft, -0.25),
        ]
        for (label, padding, direction, expectedPhysicalExpansion) in cases {
            let (inset, drawOrigin) = actualPadding(padding, direction)
            if inset != EdgeInsets(top: -padding.top, leading: -padding.leading,
                                   bottom: -padding.bottom, trailing: -padding.trailing) {
                print("TEXT_DISPLAY_PADDING_FAIL \(label): directional bounds changed")
                exit(1)
            }
            // Canvas starts at the expanded physical left/top in parent
            // coordinates. An inserted drawing origin must cancel exactly.
            let point = CGPoint(x: expectedPhysicalExpansion + drawOrigin.x,
                                y: -padding.top + drawOrigin.y)
            if point != .zero {
                print("TEXT_DISPLAY_PADDING_FAIL \(label): net origin \(point), expected zero")
                exit(1)
            }
        }
        print("TEXT_DISPLAY_PADDING_HOST_PASS RTL=origin-stable LTR=unchanged bounds=directional zero=symmetric fractional=stable")
    }
}
