import Foundation
import CoreFoundation

// Supply only the external data shapes and scalar Core Text accessors used
// by TextLayout.swift. The placement projection, collection and equality
// implementations all come from the production source. No native font is
// shaped, drawn or measured by this test.
public enum LayoutDirection { case leftToRight, rightToLeft }
public struct Text {}
public struct Anchor<Value>: Equatable { let id: Int }
public protocol PreferenceKey {}
public protocol TextAttribute: Hashable {}
final class TextRunAttributes: NSObject {
    static let key = NSAttributedString.Key("com.nurssssky.omnikit.runAttributes")
    let values: [ObjectIdentifier: AnyHashable] = [:]
}
struct CTRunStatus: OptionSet {
    let rawValue: Int
    static let rightToLeft = CTRunStatus(rawValue: 1)
}
struct CTRun {
    let position: CGPoint
    let advance: CGFloat
    let stringIndex: Int
}
struct CTLine { let width: CGFloat }

func CTRunGetGlyphCount(_ run: CTRun) -> Int { 1 }
func CTRunGetStringIndices(_ run: CTRun, _ range: CFRange, _ target: UnsafeMutablePointer<Int>) {
    precondition(range.location == 0 && range.length == 1)
    target.pointee = run.stringIndex
}
func CTRunGetPositions(_ run: CTRun, _ range: CFRange, _ target: UnsafeMutablePointer<CGPoint>) {
    precondition(range.location == 0 && range.length == 1)
    target.pointee = run.position
}
func CTRunGetStatus(_ run: CTRun) -> CTRunStatus { [] }
func CTRunGetAttributes(_ run: CTRun) -> NSDictionary { [:] }
func CTRunGetTypographicBounds(_ run: CTRun, _ range: CFRange, _ ascent: inout CGFloat,
                               _ descent: inout CGFloat, _ leading: inout CGFloat) -> Double {
    precondition(range.location == 0 && range.length == 1)
    ascent = 10; descent = 3; leading = 0
    return Double(run.advance)
}
func CTLineGetTypographicBounds(_ line: CTLine, _ ascent: inout CGFloat,
                                _ descent: inout CGFloat, _ leading: inout CGFloat) -> Double {
    ascent = 10; descent = 3; leading = 0
    return Double(line.width)
}

@main
struct TextLineEqualityHostTests {
    static func main() {
        let start = CGPoint(x: 0, y: 12)
        let end = CGPoint(x: 20, y: 30)
        let source = NSAttributedString(string: "ab")
        let glyphs = [CTRun(position: .zero, advance: 7, stringIndex: 0),
                      CTRun(position: .init(x: 7, y: 0), advance: 9, stringIndex: 1)]
        func placed(_ origin: CGPoint, text: NSAttributedString = source,
                    runs: [CTRun] = glyphs, width: CGFloat = 16) -> Text.Layout.Line {
            // TextTypesetter.measure seeds both line and raw runs with the
            // initial placement; clients can subsequently change line.origin.
            .init(line: .init(width: width), runs: runs.map {
                .init(glyphs: $0, text: text, characterIndexOffset: 0, origin: origin)
            }, origin: origin)
        }
        let original = placed(start)
        let reference = placed(end)
        var moved = original
        var checks = 0
        var failed: [String] = []
        func check(_ condition: Bool, _ label: String) {
            checks += 1
            if !condition { failed.append(label) }
        }
        check(original != reference, "different origins")
        moved.origin = end
        check(moved.elementsEqual(reference), "projected run values")
        check(moved.typographicBounds == reference.typographicBounds, "projected line bounds")
        check(moved == reference && reference == moved, "normalized origins")
        let layout = Text.Layout(lines: [original, moved], isTruncated: false)
        check(layout == Text.Layout(lines: [original, reference], isTruncated: false), "layout propagates equality")
        check(layout != Text.Layout(lines: [original, reference], isTruncated: true), "layout truncation")
        check(moved != original, "copy moved independently")
        check(moved != placed(end, text: NSAttributedString(string: "ba")), "different text")
        check(moved != placed(end, runs: Array(glyphs.reversed())), "different run order")
        check(moved != placed(end, runs: [glyphs[0]]), "different count")
        check(moved != placed(end, width: 18), "different line metrics")
        moved.origin = start
        check(moved == original, "round trip placement")
        var empty = placed(start, text: NSAttributedString(string: ""), runs: [], width: 0)
        empty.origin = end
        check(empty == placed(end, text: NSAttributedString(string: ""), runs: [], width: 0), "empty equality")
        check(empty != reference, "empty vs nonempty")
        if !failed.isEmpty {
            print("TEXT_LINE_EQUALITY_HOST_FAIL \(failed.joined(separator: ", "))")
            exit(1)
        }
        print("TEXT_LINE_EQUALITY_HOST_PASS checks=\(checks) normalizedOrigins=equal projectedRuns=2 layout=equal empty=handled")
    }
}
