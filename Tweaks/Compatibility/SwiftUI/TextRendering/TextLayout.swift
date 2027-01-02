import CoreText
import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public extension Text {
    struct Layout: RandomAccessCollection, Equatable {
        let lines: [Line]
        public let isTruncated: Bool
        public var startIndex: Int { 0 }
        public var endIndex: Int { lines.count }
        public subscript(index: Int) -> Line { lines[index] }

        @frozen
        public struct CharacterIndex: Hashable, Strideable, Sendable {
            @usableFromInline let value: Int
            public static func < (lhs: Self, rhs: Self) -> Bool { lhs.value < rhs.value }
            public func advanced(by n: Int) -> Self { Self(value: value + n) }
            public func distance(to other: Self) -> Int { other.value - value }
        }

        @frozen
        public struct TypographicBounds: Equatable, Sendable {
            public var origin: CGPoint
            public var width: CGFloat
            public var ascent: CGFloat
            public var descent: CGFloat
            public var leading: CGFloat
        }

        @frozen
        public struct DrawingOptions: OptionSet {
            public let rawValue: UInt32
            public init(rawValue: UInt32) { self.init(_clientRawValue: rawValue) }

            // The raw-value constructor is not a packaged export. The
            // client-emitted option can construct this frozen value without
            // introducing a new runtime dependency.
            @_alwaysEmitIntoClient
            @usableFromInline
            init(_clientRawValue: UInt32) { self.rawValue = _clientRawValue }

            @_alwaysEmitIntoClient
            public static var disablesSubpixelQuantization: Self { Self(_clientRawValue: 1) }
        }

        public struct Line: RandomAccessCollection, Equatable {
            let line: CTLine
            let runs: [Run]
            public var origin: CGPoint
            public var startIndex: Int { 0 }
            public var endIndex: Int { runs.count }
            public subscript(index: Int) -> Run {
                var run = runs[index]
                run.origin = origin
                return run
            }

            public var typographicBounds: TypographicBounds {
                var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
                let width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
                return TypographicBounds(origin: origin, width: CGFloat(width), ascent: ascent,
                                         descent: descent, leading: leading)
            }

            public static func == (lhs: Self, rhs: Self) -> Bool {
                // Subscript projects the current line origin into each run;
                // the raw run objects still hold their original placement.
                lhs.origin == rhs.origin && lhs.elementsEqual(rhs) && lhs.typographicBounds == rhs.typographicBounds
            }
        }

        public struct Run: RandomAccessCollection, Equatable {
            let glyphs: CTRun
            let text: NSAttributedString
            let characterIndexOffset: Int
            var origin: CGPoint
            public var startIndex: Int { 0 }
            public var endIndex: Int { CTRunGetGlyphCount(glyphs) }
            public subscript(index: Int) -> RunSlice { self[index..<(index + 1)] }
            public subscript(bounds: Range<Int>) -> RunSlice { RunSlice(run: self, indices: bounds) }
            public subscript<T: TextAttribute>(key: T.Type) -> T? {
                let attributes = CTRunGetAttributes(glyphs) as NSDictionary
                let info = attributes[TextRunAttributes.key.rawValue] as? TextRunAttributes
                return info?.values[ObjectIdentifier(key)]?.base as? T
            }

            public var layoutDirection: LayoutDirection {
                CTRunGetStatus(glyphs).contains(.rightToLeft) ? .rightToLeft : .leftToRight
            }

            public var typographicBounds: TypographicBounds { self[indices].typographicBounds }
            public var characterIndices: [CharacterIndex] { self[indices].characterIndices }

            public static func == (lhs: Self, rhs: Self) -> Bool {
                guard lhs.origin == rhs.origin, lhs.text.isEqual(to: rhs.text) else { return false }
                if lhs.glyphs === rhs.glyphs && lhs.characterIndexOffset == rhs.characterIndexOffset { return true }
                // Core Text can manufacture a run dictionary during font
                // substitution. The renderer and custom-attribute subscript
                // use that dictionary, not the source string's attributes.
                guard lhs.endIndex == rhs.endIndex, lhs.layoutDirection == rhs.layoutDirection,
                      (CTRunGetAttributes(lhs.glyphs) as NSDictionary).isEqual(CTRunGetAttributes(rhs.glyphs) as NSDictionary),
                      lhs.typographicBounds == rhs.typographicBounds, lhs.characterIndices == rhs.characterIndices else {
                    return false
                }
                // Equal whole-run width need not mean equal glyph placement.
                // RunSlice equality in turn compares its run, so traversing
                // the collection with elementsEqual here would recurse.
                let count = lhs.endIndex
                guard count > 0 else { return true }
                func match<T: Equatable>(_ zero: T, _ copy: (CTRun, CFRange, UnsafeMutablePointer<T>) -> Void) -> Bool {
                    let capacity = Swift.min(count, 64)
                    var left = Array(repeating: zero, count: capacity)
                    var right = left
                    var start = 0
                    while start < count {
                        let length = Swift.min(capacity, count - start)
                        let range = CFRange(location: start, length: length)
                        copy(lhs.glyphs, range, &left)
                        copy(rhs.glyphs, range, &right)
                        for i in 0..<length where left[i] != right[i] { return false }
                        start += length
                    }
                    return true
                }
                // Different glyphs can have the same indices and metrics.
                return match(CGGlyph.zero, CTRunGetGlyphs)
                    && match(CGPoint.zero, CTRunGetPositions) && match(CGSize.zero, CTRunGetAdvances)
            }
        }

        public struct RunSlice: RandomAccessCollection, Equatable {
            public var run: Run {
                didSet { indices = indices.clamped(to: run.startIndex..<run.endIndex) }
            }
            public var indices: Range<Int> {
                // Keep the Collection indices and the safe Core Text range
                // consistent even when a client replaces either public field.
                didSet { indices = indices.clamped(to: run.startIndex..<run.endIndex) }
            }
            public init(run: Run, indices: Range<Int>) {
                self.run = run
                self.indices = indices.clamped(to: run.startIndex..<run.endIndex)
            }

            public var startIndex: Int { indices.lowerBound }
            public var endIndex: Int { indices.upperBound }
            public subscript(index: Int) -> RunSlice { self[index..<(index + 1)] }
            public subscript(bounds: Range<Int>) -> RunSlice {
                RunSlice(run: run, indices: bounds.clamped(to: indices))
            }

            @_alwaysEmitIntoClient
            public subscript<T: TextAttribute>(key: T.Type) -> T? { run[key] }

            // The public fields are mutable. Recheck the range before every
            // Core Text call and never pass a zero length (which means "all").
            var glyphRange: CFRange {
                let safe = indices.clamped(to: run.startIndex..<run.endIndex)
                return CFRange(location: safe.lowerBound, length: safe.count)
            }

            public var typographicBounds: TypographicBounds {
                let range = glyphRange
                var position = CGPoint.zero
                var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
                var width: Double = 0
                if range.length > 0 {
                    CTRunGetPositions(run.glyphs, CFRange(location: range.location, length: 1), &position)
                    width = CTRunGetTypographicBounds(run.glyphs, range, &ascent, &descent, &leading)
                }
                let point = CGPoint(x: run.origin.x + position.x, y: run.origin.y - position.y)
                return TypographicBounds(origin: point, width: CGFloat(width), ascent: ascent,
                                         descent: descent, leading: leading)
            }

            public var characterIndices: [CharacterIndex] {
                let range = glyphRange
                guard range.length > 0 else { return [] }
                var values = [CFIndex](repeating: 0, count: range.length)
                CTRunGetStringIndices(run.glyphs, range, &values)
                // Runs from a reshaped truncation candidate refer to its
                // suffix string, not to the full resolved text. Preserve
                // unmappable indices from Core Text instead of rebasing them.
                return values.map { index in
                    let isSourceIndex = index >= 0 && index < run.text.length - run.characterIndexOffset
                    return CharacterIndex(value: isSourceIndex ? index + run.characterIndexOffset : index)
                }
            }
        }
    }

    struct LayoutKey: PreferenceKey {
        public struct AnchoredLayout: Equatable {
            public var origin: Anchor<CGPoint>
            public var layout: Text.Layout
        }
        public static var defaultValue: [AnchoredLayout] { [] }
        public static func reduce(value: inout [AnchoredLayout], nextValue: () -> [AnchoredLayout]) {
            value.append(contentsOf: nextValue())
        }
    }
}

// Preserve the internal memberwise initializer used when measuring real
// lines and runs, and supply the public zero/projection conveniences without
// adding imports for new provider entry points.
public extension Text.Layout.TypographicBounds {
    @_alwaysEmitIntoClient
    init() {
        origin = .zero
        width = 0
        ascent = 0
        descent = 0
        leading = 0
    }

    @_alwaysEmitIntoClient
    var rect: CGRect {
        CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent)
    }
}
