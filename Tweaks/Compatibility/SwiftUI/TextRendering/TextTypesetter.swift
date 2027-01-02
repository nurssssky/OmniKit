import CoreText
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

// Read the resolved string from the measured Text itself. In particular,
// localization, dynamic type and font modifiers have already been applied.
// Other layout engines and future payloads keep the original SwiftUI view.
struct TextTypesetter: Equatable {
    let source: NSAttributedString
    let size: CGSize
    let firstBaseline: CGFloat
    let lastBaseline: CGFloat
    let lineLimit: Int?
    let alignment: TextAlignment
    let direction: LayoutDirection
    let mode: Text.TruncationMode
    let spacing: CGFloat

    init?(_ dimensions: ViewDimensions) {
        guard let text = Mirror(reflecting: dimensions).descendant("guideComputer", "engine", "engine", "text"),
              let resolved = Mirror(reflecting: text).descendant("storage") as? NSAttributedString,
              let properties = Mirror(reflecting: text).descendant("layoutProperties") else { return nil }
        // Check the glyph source after stripping recognized custom-attribute
        // markers, not the native string that contains those invisible markers.
        let resolvedSource = TextRunAttributes.resolve(resolved)
        guard Self.supportsGlyphDrawing(resolvedSource) else { return nil }
        let options = Mirror(reflecting: properties)
        source = resolvedSource
        size = CGSize(width: dimensions.width, height: dimensions.height)
        firstBaseline = dimensions[textBaseline(last: false)]
        lastBaseline = dimensions[textBaseline(last: true)]
        lineLimit = options.descendant("lineLimit") as? Int
        alignment = options.descendant("multilineTextAlignment") as? TextAlignment ?? .leading
        mode = options.descendant("truncationMode") as? Text.TruncationMode ?? .tail
        direction = options.descendant("layoutDirection") as? LayoutDirection ?? .leftToRight
        spacing = options.descendant("lineSpacing") as? CGFloat ?? 0
    }

    // CTRunDraw renders glyphs, but embedded objects can reserve space or
    // elide glyphs via run delegates and require their own drawing code.
    // Keep the mounted native Text visible for unsupported input instead of
    // masking its attachments and drawing only the remaining glyphs.
    static func supportsGlyphDrawing(_ source: NSAttributedString) -> Bool {
        guard source.length > 0 else { return true }
        let delegateKey = NSAttributedString.Key(kCTRunDelegateAttributeName as String)
        var supported = true
        source.enumerateAttributes(in: NSRange(location: 0, length: source.length)) { attributes, _, stop in
            if attributes[.attachment] != nil || attributes[delegateKey] != nil {
                supported = false
                stop.pointee = true
            }
        }
        return supported
    }

    private func truncated(_ line: CTLine, at offset: Int, width: Double) -> CTLine {
        let attributes = source.attributes(at: offset, effectiveRange: nil)
        let token = NSAttributedString(string: "…", attributes: attributes)
        let ellipsis = CTLineCreateWithAttributedString(token)
        let type: CTLineTruncationType
        switch mode {
        case .head: type = .start
        case .middle: type = .middle
        default: type = .end
        }
        // Core Text returns nil when a required truncation token is
        // wider than the line. In that case clip without a token rather
        // than falling back to an ellipsis that overflows the layout.
        let fittingToken: CTLine? = CTLineGetTypographicBounds(ellipsis, nil, nil, nil) <= width ? ellipsis : nil
        func clippedLine(_ candidate: CTLine) -> CTLine {
            if let result = CTLineCreateTruncatedLine(candidate, width, type, fittingToken) { return result }
            return fittingToken ?? CTLineCreateWithAttributedString(NSAttributedString(string: ""))
        }
        let range = CTLineGetStringRange(line)
        var visible = source.attributedSubstring(from: NSRange(location: range.location, length: range.length))
        if mode == .tail, let terminator = visible.string.last, terminator.isNewline {
            // Never pull glyphs across a hard break for tail truncation.
            // A fitting ellipsis goes before the terminator (including CRLF).
            if fittingToken != nil {
                let contentLength = visible.length - String(terminator).utf16.count
                visible = visible.attributedSubstring(from: NSRange(location: 0, length: contentLength))
            }
        } else {
            let rest = source.attributedSubstring(from: NSRange(location: offset, length: source.length - offset))
            let candidate = CTLineCreateWithAttributedString(rest)
            if CTLineGetTypographicBounds(candidate, nil, nil, nil) > width {
                return clippedLine(candidate)
            }
        }
        if fittingToken == nil {
            let visibleLine = CTLineCreateWithAttributedString(visible)
            if CTLineGetTypographicBounds(visibleLine, nil, nil, nil) <= width { return visibleLine }
            return clippedLine(visibleLine)
        }
        let joined = NSMutableAttributedString(attributedString: visible)
        joined.append(token)
        return clippedLine(CTLineCreateWithAttributedString(joined))
    }

    func measure() -> Text.Layout {
        let width = Double(size.width)
        guard width.isFinite, width > 0, size.height > 0, source.length > 0 else {
            return Text.Layout(lines: [], isTruncated: source.length > 0)
        }
        let typesetter = CTTypesetterCreateWithAttributedString(source)
        let limit = Swift.max(1, lineLimit ?? Int.max)
        let flush: CGFloat
        switch alignment {
        case .center: flush = 0.5
        case .trailing: flush = direction == .rightToLeft ? 0 : 1
        default: flush = direction == .rightToLeft ? 1 : 0
        }

        var lines: [Text.Layout.Line] = []
        var offset = 0
        var baseline = firstBaseline
        var clipped = false
        while offset < source.length && lines.count < limit {
            let count = CTTypesetterSuggestLineBreak(typesetter, offset, width)
            guard count > 0, count <= source.length - offset else { clipped = true; break }
            let range = CFRange(location: offset, length: count)
            var line = CTTypesetterCreateLine(typesetter, range)
            var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            let extent = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            if let prior = lines.last {
                let metrics = prior.typographicBounds
                baseline = Swift.min(lastBaseline, prior.origin.y + ceil(metrics.descent + metrics.leading + spacing + ascent))
            }
            let final = lines.count + 1 == limit || baseline >= lastBaseline - 0.5
            var characterIndexOffset = 0
            if (final && offset + count < source.length) || extent - CTLineGetTrailingWhitespaceWidth(line) > width + 0.5 {
                line = truncated(line, at: offset, width: width)
                characterIndexOffset = offset
                clipped = true
            }
            let origin = CGPoint(x: CTLineGetPenOffsetForFlush(line, flush, width), y: baseline)
            let runs = (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).map {
                Text.Layout.Run(glyphs: $0, text: source, characterIndexOffset: characterIndexOffset, origin: origin)
            }
            lines.append(Text.Layout.Line(line: line, runs: runs, origin: origin))
            offset += count
            if clipped || final { break }
        }
        return Text.Layout(lines: lines, isTruncated: clipped || offset < source.length)
    }
}

// The system module exposes public baseline getters only to SDK clients.
@_silgen_name("omnikit_textBaseline")
private func textBaseline(last: Bool) -> VerticalAlignment
