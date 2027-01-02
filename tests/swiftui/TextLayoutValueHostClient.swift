import Foundation
import TextLayoutProvider

// Separate client using the documented projection conveniences. Only the
// input glyph metrics/attributes in the provider fixture are stand-ins.
@main
struct TextLayoutValueHostClient {
    static func main() {
        var count = 0
        func check(_ actual: Bool, _ label: String) {
            precondition(actual, label)
            count += 1
        }
        var bounds = Text.Layout.TypographicBounds()
        check(bounds.origin == .zero && bounds.width == 0 &&
              bounds.ascent == 0 && bounds.descent == 0 && bounds.leading == 0, "empty")
        check(bounds.rect == .zero, "empty rectangle")
        for (x, y, width, ascent, descent) in [(0.0, 0.0, 18.0, 9.0, 4.0),
                (-4, 20, 7, 3.5, 1.25), (30, -10, 0, 0, 2)] {
            bounds.origin = CGPoint(x: x, y: y)
            bounds.width = width
            bounds.ascent = ascent
            bounds.descent = descent
            for leading in [0.0, 11.0, -2.0] {
                bounds.leading = leading
                check(bounds.rect == CGRect(x: x, y: y - ascent, width: width,
                                            height: ascent + descent), "baseline projection excludes leading")
            }
        }

        let flag = Text.Layout.DrawingOptions.disablesSubpixelQuantization
        let flags: Text.Layout.DrawingOptions = [.disablesSubpixelQuantization]
        let empty: Text.Layout.DrawingOptions = []
        check(flag.rawValue == 1, "named bit")
        check(flags.contains(flag) && !empty.contains(flag), "option set semantics")

        let run = TextLayoutValueFixture.run(tag: 7)
        let untagged = TextLayoutValueFixture.run(tag: nil)
        for indices in [0..<3, 0..<1, 1..<2, 1..<3, 3..<3] {
            var slice = run[indices]
            check(slice[TextLayoutValueFixture.Tag.self] == run[TextLayoutValueFixture.Tag.self],
                  "slice forwards custom attribute")
            check(slice[TextLayoutValueFixture.Tag.self]?.value == 7, "slice sees run value")
            check(slice[TextLayoutValueFixture.Absent.self] == nil, "missing attribute")
            let metrics = slice.typographicBounds
            check(metrics.rect == CGRect(x: metrics.origin.x,
                                        y: metrics.origin.y - metrics.ascent,
                                        width: metrics.width,
                                        height: metrics.ascent + metrics.descent), "slice bounds rectangle")
            slice.run = untagged
            check(slice[TextLayoutValueFixture.Tag.self] == nil, "replaced run attribute")
        }
        print("TEXT_LAYOUT_VALUE_SOURCE_CLIENT_PASS cases=\(count)")
    }
}
