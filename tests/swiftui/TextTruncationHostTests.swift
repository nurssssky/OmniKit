import Foundation
import CoreFoundation

// Model the data passed into the production typesetter and the documented
// width/no-token outcomes of Core Text truncation. These are deterministic
// measurements, not real shaping, font fallback, or a native SwiftUI layout.
enum TextAlignment: Equatable { case leading, center, trailing }
enum LayoutDirection: Equatable { case leftToRight, rightToLeft }
enum VerticalAlignment { case first, last }

struct Text {
    enum TruncationMode: Equatable { case head, middle, tail }
    struct Layout {
        struct Run {
            let glyphs: CTRun
            let text: NSAttributedString
            let characterIndexOffset: Int
            let origin: CGPoint
        }
        struct Line {
            let line: CTLine
            let runs: [Run]
            let origin: CGPoint
            var typographicBounds: (descent: CGFloat, leading: CGFloat) { (2, 0) }
        }
        let lines: [Line]
        let isTruncated: Bool
    }
}
enum TextRunAttributes {
    static func resolve(_ source: NSAttributedString) -> NSAttributedString { source }
}
extension NSAttributedString.Key {
    static let attachment = Self("attachment")
}
let kCTRunDelegateAttributeName = "delegate"

struct LayoutProperties {
    let lineLimit: Int
    let multilineTextAlignment: TextAlignment
    let layoutDirection: LayoutDirection
    let truncationMode: Text.TruncationMode
    let lineSpacing: CGFloat = 0
}
struct MeasuredText {
    let storage: NSAttributedString
    let layoutProperties: LayoutProperties
}
struct Engine { let text: MeasuredText }
struct OuterEngine { let engine: Engine }
struct GuideComputer { let engine: OuterEngine }
struct ViewDimensions {
    let width: CGFloat
    let height: CGFloat
    let guideComputer: GuideComputer
    let first: CGFloat
    let last: CGFloat
    subscript(alignment: VerticalAlignment) -> CGFloat { alignment == .first ? first : last }
}

@_silgen_name("omnikit_textBaseline")
func hostTextBaseline(last: Bool) -> VerticalAlignment { last ? .last : .first }

struct CTRun {}
struct CTTypesetter { let source: NSAttributedString }

private func isLineBreak(_ unit: UInt16) -> Bool {
    unit == 0x0A || unit == 0x0D || unit == 0x2028 || unit == 0x2029
}

struct CTLine {
    let text: String
    let range: CFRange
    var width: Double {
        text.utf16.reduce(0) { total, unit in
            total + (unit == 0x2026 ? 6 : isLineBreak(unit) ? 0 : 2)
        }
    }
}
enum CTLineTruncationType { case start, middle, end }

func CTLineCreateWithAttributedString(_ string: NSAttributedString) -> CTLine {
    CTLine(text: string.string, range: .init(location: 0, length: string.length))
}
func CTTypesetterCreateWithAttributedString(_ source: NSAttributedString) -> CTTypesetter {
    CTTypesetter(source: source)
}
func CTTypesetterSuggestLineBreak(_ typesetter: CTTypesetter, _ offset: Int, _ width: Double) -> Int {
    let units = Array(typesetter.source.string.utf16)
    var extent = 0.0
    var end = offset
    while end < units.count {
        if isLineBreak(units[end]) {
            let length = units[end] == 0x0D && end + 1 < units.count && units[end + 1] == 0x0A ? 2 : 1
            return end + length - offset
        }
        // Select at least one source character in the oversize test. This
        // controls the input to the provider after the line-break decision.
        if end > offset && extent + 2 > width { break }
        extent += 2
        end += 1
    }
    return end - offset
}
func CTTypesetterCreateLine(_ typesetter: CTTypesetter, _ range: CFRange) -> CTLine {
    CTLine(text: typesetter.source.attributedSubstring(from: .init(location: range.location, length: range.length)).string,
           range: range)
}
func CTLineGetStringRange(_ line: CTLine) -> CFRange { line.range }
func CTLineGetTypographicBounds(_ line: CTLine, _ ascent: UnsafeMutablePointer<CGFloat>?,
                                 _ descent: UnsafeMutablePointer<CGFloat>?, _ leading: UnsafeMutablePointer<CGFloat>?) -> Double {
    ascent?.pointee = 8; descent?.pointee = 2; leading?.pointee = 0
    return line.width
}
func CTLineGetTrailingWhitespaceWidth(_ line: CTLine) -> Double { 0 }
func CTLineGetPenOffsetForFlush(_ line: CTLine, _ flush: CGFloat, _ width: Double) -> Double {
    Double(flush) * (width - line.width)
}
func CTLineGetGlyphRuns(_ line: CTLine) -> Any { line.text.isEmpty ? [CTRun]() : [CTRun()] }

var truncationCalls: [(line: String, token: String?)] = []
func CTLineCreateTruncatedLine(_ line: CTLine, _ width: Double, _ type: CTLineTruncationType, _ token: CTLine?) -> CTLine? {
    truncationCalls.append((line.text, token?.text))
    if line.width <= width { return line }
    // Documented: when truncation is needed and the token is wider than
    // the requested width, Core Text returns NULL. Without a token, clip
    // the remaining glyphs. The exact glyph shaping is not modeled.
    if let token = token, token.width > width { return nil }
    let remainingWidth = width - (token?.width ?? 0)
    var selected = ""
    var available = remainingWidth
    let glyphs = Array(line.text.filter { !$0.isNewline })
    for glyph in (type == .start ? Array(glyphs.reversed()) : glyphs) {
        let extent = glyph == "…" ? 6.0 : 2.0
        guard available >= extent else { break }
        selected.append(glyph)
        available -= extent
    }
    if type == .start { selected = String(selected.reversed()) }
    let result = type == .start ? (token?.text ?? "") + selected : selected + (token?.text ?? "")
    return CTLine(text: result, range: .init(location: 0, length: result.utf16.count))
}

@main
struct TextTruncationHostTests {
    static func main() {
        var checks = 0
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            checks += 1
            if !condition { failures.append(label) }
        }
        func measure(_ text: String, width: CGFloat, mode: Text.TruncationMode = .tail,
                     alignment: TextAlignment = .trailing, limit: Int = 1) -> Text.Layout {
            let options = LayoutProperties(lineLimit: limit, multilineTextAlignment: alignment,
                                           layoutDirection: .leftToRight, truncationMode: mode)
            let measured = MeasuredText(storage: NSAttributedString(string: text), layoutProperties: options)
            let dimensions = ViewDimensions(width: width, height: 10 * CGFloat(limit),
                guideComputer: .init(engine: .init(engine: .init(text: measured))),
                first: 8, last: 8 + 10 * CGFloat(limit - 1))
            return TextTypesetter(dimensions)!.measure()
        }
        func checkFits(_ layout: Text.Layout, width: Double, _ label: String) {
            check(layout.isTruncated && !layout.lines.isEmpty, "\(label): truncated layout")
            for line in layout.lines {
                check(line.line.width <= width, "\(label): width \(line.line.width) <= \(width)")
                check(line.origin.x >= 0, "\(label): trailing origin not negative")
            }
        }
        for mode in [Text.TruncationMode.head, .middle, .tail] {
            for width in [1.0, 3.0, 5.0] {
                truncationCalls = []
                let layout = measure("abcdefgh", width: width, mode: mode)
                checkFits(layout, width: width, "soft \(mode) \(width)")
                check(!layout.lines.last!.line.text.contains("…"), "oversize token not emitted")
                check(truncationCalls.contains { $0.token == nil }, "no-token clipping")
                truncationCalls = []
                let hardBreak = measure("a\nbbbbbbb", width: width, mode: mode)
                checkFits(hardBreak, width: width, "hard \(mode) \(width)")
                check(!hardBreak.lines.last!.line.text.contains("…"), "hard break oversize token not emitted")
            }
        }

        // Hard-break branch where the whole remaining string fits but the
        // added ellipsis does not. Retain the visible first line only.
        let first = measure("a\nb", width: 5)
        checkFits(first, width: 5, "hard break fitting suffix")
        check(first.lines[0].line.text == "a\n", "preserve visible hard-break line")
        // A longer *hidden* paragraph must not put its own glyphs on the
        // previous line. Exercise both clipping without a token and a width
        // at which the complete visible text and the ellipsis fit.
        for (width, expected) in [(5.0, "a"), (10.0, "a…"), (12.0, "a…")] {
            for hidden in ["b", String(repeating: "b", count: 40)] {
                let result = measure("a\n" + hidden, width: width)
                let rendered = result.lines.first?.line.text.filter { $0 != "\n" }
                check(result.isTruncated && rendered == expected,
                      "hard tail width \(width), hidden count \(hidden.count): \(rendered ?? "none")")
            }
        }
        // A hard terminator is not rendered before the fitting marker. The
        // retained astral glyph occupies two UTF-16 units, as does CRLF.
        for separator in ["\n", "\r", "\r\n", "\u{2028}", "\u{2029}"] {
            for hidden in ["b", String(repeating: "b", count: 40)] {
                let result = measure("🐈" + separator + hidden, width: 14)
                check(result.isTruncated && result.lines.first?.line.text == "🐈…",
                      "hard tail keeps UTF-16 prefix, separator \(Array(separator.utf16)), hidden count \(hidden.count)")
            }
        }
        let laterHardBreak = measure("xy\na\n" + String(repeating: "b", count: 40), width: 10, limit: 2)
        check(laterHardBreak.lines.count == 2 && laterHardBreak.lines.last?.line.text.filter { $0 != "\n" } == "a…",
              "second line stops at its own hard break")
        check(laterHardBreak.lines.last?.runs.first?.characterIndexOffset == 3, "hard break retains absolute suffix offset")
        let wrapped = measure("ab\ncd\nefgh", width: 4, limit: 2)
        checkFits(wrapped, width: 4, "later truncation")
        check(wrapped.lines.count == 2, "visible prior line retained")
        check(wrapped.lines.last?.runs.first?.characterIndexOffset == 3, "later suffix rebased exactly once")
        for width in [6.0, 8.0, 10.0] {
            let fittingToken = measure("abcdefgh", width: width)
            checkFits(fittingToken, width: width, "fitting token \(width)")
            check(fittingToken.lines.last!.line.text.contains("…"), "keep fitting token")
        }
        let normal = measure("ab", width: 10)
        check(!normal.isTruncated, "ordinary text not truncated")
        check(normal.lines[0].line.text == "ab", "ordinary text preserved")
        if !failures.isEmpty {
            print("TEXT_TRUNCATION_HOST_FAIL \(failures.count)/\(checks): \(failures.joined(separator: ", "))")
            exit(1)
        }
        print("TEXT_TRUNCATION_HOST_PASS checks=\(checks) oversizedToken=clipped fittingToken=retained")
    }
}
