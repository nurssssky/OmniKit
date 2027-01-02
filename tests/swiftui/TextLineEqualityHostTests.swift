import Foundation
import CoreFoundation

// Supply only the external data shapes and Core Text accessors used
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
    let values: [ObjectIdentifier: AnyHashable]
    init(_ values: [ObjectIdentifier: AnyHashable]) { self.values = values }
}
struct CTRunStatus: OptionSet {
    let rawValue: Int
    static let rightToLeft = CTRunStatus(rawValue: 1)
}
typealias CGGlyph = UInt16
struct TestGlyph {
    var id: CGGlyph = 1
    let position: CGPoint
    let advance: CGFloat
    let stringIndex: Int
}
final class CTRun {
    let glyphs: [TestGlyph]
    let status: CTRunStatus
    let attributes: NSDictionary
    init(_ glyphs: [TestGlyph], status: CTRunStatus = [], attributes: NSDictionary = [:]) {
        self.attributes = attributes
        self.glyphs = glyphs
        self.status = status
    }
    convenience init(position: CGPoint, advance: CGFloat, stringIndex: Int) {
        self.init([TestGlyph(position: position, advance: advance, stringIndex: stringIndex)])
    }
}
struct CTLine { let width: CGFloat }

func CTRunGetGlyphCount(_ run: CTRun) -> Int { run.glyphs.count }
private func glyphs(_ run: CTRun, _ range: CFRange) -> ArraySlice<TestGlyph> {
    precondition(range.length > 0 && range.location >= 0 && range.length <= run.glyphs.count - range.location)
    return run.glyphs[range.location..<(range.location + range.length)]
}
func CTRunGetGlyphs(_ run: CTRun, _ range: CFRange, _ target: UnsafeMutablePointer<CGGlyph>) {
    for (i, glyph) in glyphs(run, range).enumerated() { target[i] = glyph.id }
}
func CTRunGetStringIndices(_ run: CTRun, _ range: CFRange, _ target: UnsafeMutablePointer<Int>) {
    for (i, glyph) in glyphs(run, range).enumerated() { target[i] = glyph.stringIndex }
}
func CTRunGetPositions(_ run: CTRun, _ range: CFRange, _ target: UnsafeMutablePointer<CGPoint>) {
    for (i, glyph) in glyphs(run, range).enumerated() { target[i] = glyph.position }
}
func CTRunGetAdvances(_ run: CTRun, _ range: CFRange, _ target: UnsafeMutablePointer<CGSize>) {
    for (i, glyph) in glyphs(run, range).enumerated() { target[i] = CGSize(width: glyph.advance, height: 0) }
}
func CTRunGetStatus(_ run: CTRun) -> CTRunStatus { run.status }
func CTRunGetAttributes(_ run: CTRun) -> NSDictionary { run.attributes }
func CTRunGetTypographicBounds(_ run: CTRun, _ range: CFRange, _ ascent: inout CGFloat,
                               _ descent: inout CGFloat, _ leading: inout CGFloat) -> Double {
    ascent = 10; descent = 3; leading = 0
    return Double(glyphs(run, range).reduce(0) { $0 + $1.advance })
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

        // All metrics and indices match. A renderer still observes a different
        // layout direction; equality must not hide that difference.
        let values = [TestGlyph(position: .zero, advance: 4, stringIndex: 0),
                      TestGlyph(position: .init(x: 4, y: 0), advance: 6, stringIndex: 1)]
        func line(_ data: [TestGlyph], _ status: CTRunStatus = [], text: NSAttributedString = source) -> Text.Layout.Line {
            placed(start, text: text, runs: [CTRun(data, status: status)], width: data.reduce(0) { $0 + $1.advance })
        }
        let ltr = line(values)
        let rtl = line(values, .rightToLeft)
        check(ltr[0].layoutDirection != rtl[0].layoutDirection, "direction oracle")
        check(ltr[0].typographicBounds == rtl[0].typographicBounds, "direction-independent whole bounds")
        check(ltr[0] != rtl[0], "run direction")
        check(ltr[0][0] != rtl[0][0], "slice direction")
        check(ltr != rtl, "line propagates direction")
        check(Text.Layout(lines: [ltr], isTruncated: false) != Text.Layout(lines: [rtl], isTruncated: false),
              "layout propagates direction")
        check(rtl == line(values, .rightToLeft), "independent equal rtl run")

        let widerFirst = line([.init(position: .zero, advance: 6, stringIndex: 0),
                               .init(position: .init(x: 4, y: 0), advance: 4, stringIndex: 1)])
        let shiftedSecond = line([values[0], .init(position: .init(x: 4, y: 2), advance: 6, stringIndex: 1)])
        for changed in [widerFirst, shiftedSecond] {
            check(ltr[0].typographicBounds == changed[0].typographicBounds, "whole-run bounds unchanged")
            check(ltr[0].characterIndices == changed[0].characterIndices, "source indices unchanged")
            check(ltr != changed, "line detects changed glyph placement")
        }
        check(ltr[0][0].typographicBounds.width != widerFirst[0][0].typographicBounds.width, "slice width oracle")
        check(ltr[0][0] != widerFirst[0][0], "slice detects different advance")
        check(ltr[0][1].typographicBounds.origin != shiftedSecond[0][1].typographicBounds.origin, "slice origin oracle")
        check(ltr[0][1] != shiftedSecond[0][1], "slice detects different position")
        var many = (0..<130).map { TestGlyph(position: CGPoint(x: $0, y: 0), advance: 1, stringIndex: $0) }
        let manyText = NSAttributedString(string: String(repeating: "A", count: many.count))
        let manyLine = line(many, text: manyText)
        check(manyLine == line(many, text: manyText), "equal long independent runs")
        many[129] = .init(position: CGPoint(x: 129, y: 1), advance: 1, stringIndex: 129)
        check(manyLine != line(many, text: manyText), "last glyph in long run")
        check(line([]) == line([]), "empty runs")

        // Identical source text and metrics don't determine the shaped glyphs.
        // Compare a glyph past two complete comparison buffers.
        many[129] = .init(id: 9, position: CGPoint(x: 129, y: 0), advance: 1, stringIndex: 129)
        let changedGlyph = line(many, text: manyText)
        check(manyLine[0].typographicBounds == changedGlyph[0].typographicBounds, "glyph metrics unchanged")
        check(manyLine[0].characterIndices == changedGlyph[0].characterIndices, "glyph indices unchanged")
        check(manyLine[0] != changedGlyph[0], "different glyph ID")
        check(manyLine != changedGlyph, "different glyph propagates to line")

        // Core Text can manufacture run dictionaries (e.g. substituted
        // fonts). Compare dictionaries by value, not their addresses, and
        // distinguish attributes read directly by a custom renderer.
        struct Tag: TextAttribute { let value: Int }
        func attributedLine(_ attributes: NSDictionary) -> Text.Layout.Line {
            placed(start, runs: [CTRun(values, attributes: attributes)], width: 10)
        }
        let first = attributedLine(["font": "A"])
        let same = attributedLine(["font": "A"])
        let alternate = attributedLine(["font": "B"])
        check(first == same, "independent equivalent attribute dictionaries")
        check(first != alternate, "different resolved font")
        let info = TextRunAttributes([ObjectIdentifier(Tag.self): AnyHashable(Tag(value: 7))])
        let tagged = attributedLine([TextRunAttributes.key.rawValue: info])
        let plain = attributedLine([:])
        check(tagged[0][Tag.self] == Tag(value: 7) && plain[0][Tag.self] == nil, "custom attribute lookup oracle")
        check(tagged[0] != plain[0], "different custom attributes")
        check(tagged[0][0] != plain[0][0], "different custom attributes propagate to slice")
        if !failed.isEmpty {
            print("TEXT_LINE_EQUALITY_HOST_FAIL \(failed.joined(separator: ", "))")
            exit(1)
        }
        print("TEXT_LINE_EQUALITY_HOST_PASS checks=\(checks) normalizedOrigins=equal direction=checked placement=checked glyphs=checked attributes=checked empty=handled")
    }
}
