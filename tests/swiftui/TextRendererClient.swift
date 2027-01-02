import Foundation
import SwiftUI
import UIKit

private struct RenderTag: TextAttribute { let value: Int }
private struct RenderDetail: TextAttribute { let value: String }

private struct RenderGlyph: Equatable {
    let offset: Int
    let tag: Int?
    let detail: String?
    let rtl: Bool
}

private struct RenderLine: Equatable {
    let origin: CGPoint
    let glyphs: [RenderGlyph]
}

private struct RenderSnapshot: Equatable {
    let lines: [RenderLine]
    let truncated: Bool

    var glyphs: [RenderGlyph] { lines.flatMap(\.glyphs) }

    init(_ layout: Text.Layout) {
        precondition(layout.startIndex == 0)
        precondition(layout.distance(from: layout.startIndex, to: layout.endIndex) == layout.count)
        precondition(Array(layout.reversed()).count == layout.count)
        let base = layout.flatMap { $0.flatMap { $0.characterIndices } }.first
        let zero = Text.Layout.TypographicBounds()
        precondition(zero.rect == .zero)
        precondition(Text.Layout.DrawingOptions.disablesSubpixelQuantization.rawValue == 1)

        func checkBounds(_ bounds: Text.Layout.TypographicBounds) {
            let values = [bounds.origin.x, bounds.origin.y, bounds.width,
                          bounds.ascent, bounds.descent, bounds.leading]
            precondition(values.allSatisfy(\.isFinite))
            precondition(bounds.rect == CGRect(x: bounds.origin.x,
                                               y: bounds.origin.y - bounds.ascent,
                                               width: bounds.width, height: bounds.ascent + bounds.descent))
        }

        lines = layout.map { line in
            precondition(line.startIndex == 0)
            precondition(line.distance(from: line.startIndex, to: line.endIndex) == line.count)
            checkBounds(line.typographicBounds)
            precondition(line.typographicBounds.origin == line.origin)
            var glyphs: [RenderGlyph] = []
            for run in line {
                precondition(run.startIndex == 0 && run.characterIndices.count == run.count)
                precondition(run.distance(from: run.startIndex, to: run.endIndex) == run.count)
                checkBounds(run.typographicBounds)
                let all = run[run.startIndex..<run.endIndex]
                precondition(all.characterIndices == run.characterIndices)
                precondition(all.typographicBounds == run.typographicBounds)
                precondition(all[RenderTag.self] == run[RenderTag.self])
                precondition(all[RenderDetail.self] == run[RenderDetail.self])
                let empty = Text.Layout.RunSlice(run: run, indices: run.endIndex..<run.endIndex)
                precondition(empty.isEmpty && empty.characterIndices.isEmpty)
                precondition(empty.typographicBounds.width == 0)
                // Never pass a corrupted/empty range to Core Text as "all glyphs".
                var invalid = all
                invalid.indices = (run.endIndex + 1)..<(run.endIndex + 3)
                precondition(invalid.characterIndices.isEmpty && invalid.typographicBounds.width == 0)
                if run.count > 1 {
                    let tail = run[1..<run.endIndex]
                    precondition(tail.startIndex == 1 && tail.count == run.count - 1)
                    precondition(tail.characterIndices == Array(run.characterIndices.dropFirst()))
                    precondition(tail[tail.startIndex].count == 1)
                }
                for k in run.indices {
                    let slice = run[k]
                    let index = run.characterIndices[k]
                    precondition(slice.count == 1 && slice.characterIndices == [index])
                    precondition(index.distance(to: index.advanced(by: 1)) == 1)
                    precondition(slice[RenderTag.self] == run[RenderTag.self])
                    precondition(slice[RenderDetail.self] == run[RenderDetail.self])
                    checkBounds(slice.typographicBounds)
                    if let base {
                        glyphs.append(RenderGlyph(offset: base.distance(to: index),
                                                  tag: slice[RenderTag.self]?.value,
                                                  detail: slice[RenderDetail.self]?.value,
                                                  rtl: run.layoutDirection == .rightToLeft))
                    }
                }
            }
            if let run = line.first {
                var copy = line
                copy.origin.x += 3
                let original = run.typographicBounds.origin
                let moved = copy[copy.startIndex].typographicBounds.origin
                precondition(abs(moved.x - original.x - 3) < 0.001 && copy != line)
            }
            return RenderLine(origin: line.origin, glyphs: glyphs)
        }
        truncated = layout.isTruncated
    }
}

// Capture value snapshots, not SwiftUI/Core Text objects, from Canvas and Layout.
private final class RenderRecorder {
    private let lock = NSLock()
    private var records: [RenderSnapshot] = []
    private var measured: [CGSize] = []
    private var points: [CGPoint] = []
    private var appearances = 0

    private func locked<T>(_ action: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return action()
    }
    var count: Int { locked { records.count } }
    var latest: RenderSnapshot? { locked { records.last } }
    var measurements: [CGSize] { locked { measured } }
    var anchors: [CGPoint] { locked { points } }
    var appearanceCount: Int { locked { appearances } }

    func record(_ layout: Text.Layout) {
        let value = RenderSnapshot(layout)
        locked { records.append(value) }
    }
    func recordSizes(_ sizes: [CGSize]) { locked { measured.append(contentsOf: sizes) } }
    func appeared() { locked { appearances += 1 } }
    func recordAnchors(_ values: [Text.LayoutKey.AnchoredLayout], proxy: GeometryProxy) -> Color {
        let anchors = values.map { proxy[$0.origin] }
        precondition(values.allSatisfy { !$0.layout.isEmpty })
        locked { points = anchors }
        return .clear
    }
}

private struct PlainTextRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}

// Explicit client-side generic dispatch, rather than only testing the
// backport's own calls to concrete renderer witnesses.
@inline(never)
private func dispatchTextDraw<R: TextRenderer>(_ renderer: R, _ layout: Text.Layout,
                                               _ context: inout GraphicsContext) {
    renderer.draw(layout: layout, in: &context)
}

@inline(never)
private func dispatchTextMeasure<R: TextRenderer>(_ renderer: R, _ proposal: ProposedViewSize,
                                                  _ text: TextProxy) -> CGSize {
    renderer.sizeThatFits(proposal: proposal, text: text)
}

@inline(never)
private func dispatchTextPadding<R: TextRenderer>(_ renderer: R) -> EdgeInsets {
    renderer.displayPadding
}

// Deliberately omit the size and padding requirements to exercise SDK defaults.
private struct DefaultTextProbe: TextRenderer {
    let recorder: RenderRecorder
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        recorder.record(layout)
        dispatchTextDraw(PlainTextRenderer(), layout, &context)
    }
}

private enum RenderMode { case line, run, slices, blank, opacity, shifted }

private struct TextProbe: TextRenderer {
    let recorder: RenderRecorder
    let mode: RenderMode
    var alpha: Double = 1
    var invalidSize = false
    var padding = EdgeInsets()

    var animatableData: Double {
        get { alpha }
        set { alpha = newValue }
    }

    var displayPadding: EdgeInsets {
        let zero = dispatchTextPadding(PlainTextRenderer())
        precondition(zero.top == 0 && zero.leading == 0 && zero.bottom == 0 && zero.trailing == 0)
        return padding
    }

    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        let native = dispatchTextMeasure(PlainTextRenderer(), proposal, text)
        let ideal = text.sizeThatFits(.unspecified)
        let narrow = text.sizeThatFits(ProposedViewSize(width: 60, height: nil))
        recorder.recordSizes([native, ideal, narrow])
        return invalidSize ? CGSize(width: -1, height: CGFloat.infinity) : native
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        recorder.record(layout)
        switch mode {
        case .line:
            for line in layout { context.draw(line) }
        case .run:
            for line in layout {
                for run in line { context.draw(run) }
            }
        case .slices:
            for line in layout {
                for run in line {
                    for slice in run { context.draw(slice) }
                    var empty = Text.Layout.RunSlice(run: run, indices: run.endIndex..<run.endIndex)
                    context.draw(empty, options: .disablesSubpixelQuantization)
                    empty.indices = (run.endIndex + 1)..<(run.endIndex + 2)
                    context.draw(empty)
                }
            }
        case .blank:
            // No renderer pixels. The native Text must not leak underneath.
            break
        case .opacity:
            var dim = context
            dim.opacity = alpha
            for line in layout { dim.draw(line) }
        case .shifted:
            var shifted = context
            shifted.translateBy(x: 8, y: 3)
            for line in layout { shifted.draw(line) }
        }
    }
}

private struct TextPixels: Equatable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init(_ image: UIImage) {
        let source = image.cgImage!
        let w = source.width, h = source.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        data.withUnsafeMutableBytes { raw in
            let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            let context = CGContext(data: raw.baseAddress, width: w, height: h,
                                    bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: flags)!
            context.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
        }
        width = w
        height = h
        rgba = data
    }

    private func hasInk(_ i: Int) -> Bool { min(rgba[i], min(rgba[i + 1], rgba[i + 2])) < 225 }
    var ink: Int { stride(from: 0, to: rgba.count, by: 4).filter(hasInk).count }
    var darkness: Double {
        // Explicit intermediate types avoid Xcode 16.4's constraint solver
        // timing out on the nested generic reduce/min expression.
        var total: Double = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let gb: UInt8 = min(rgba[i + 1], rgba[i + 2])
            let darkest: UInt8 = min(rgba[i], gb)
            total = total + 255 - Double(darkest)
        }
        return total
    }

    func overlap(_ other: Self) -> Int {
        precondition(width == other.width && height == other.height)
        return stride(from: 0, to: rgba.count, by: 4).filter { hasInk($0) && other.hasInk($0) }.count
    }

    func difference(_ other: Self) -> Int {
        precondition(width == other.width && height == other.height)
        return stride(from: 0, to: rgba.count, by: 4).filter { i in
            (0..<3).contains { abs(Int(rgba[i + $0]) - Int(other.rgba[i + $0])) > 18 }
        }.count
    }

    func colorPixels(_ primary: Int) -> Int {
        let a = (primary + 1) % 3, b = (primary + 2) % 3
        var count = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let value = Int(rgba[i + primary])
            let first = Int(rgba[i + a])
            let second = Int(rgba[i + b])
            if value >= first + 35 && value >= second + 35 { count += 1 }
        }
        return count
    }
}

@MainActor
private final class HostedTextProbe {
    let window: UIWindow
    let host: UIHostingController<AnyView>

    init<V: View>(_ root: V) {
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 260, height: 170))
        host = UIHostingController(rootView: Self.wrap(root))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.backgroundColor = .white
    }

    private static func wrap<V: View>(_ content: V) -> AnyView {
        AnyView(content.environment(\.colorScheme, .light)
                       .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                       .frame(width: 260, height: 170, alignment: .topLeading)
                       .background(Color.white))
    }

    func replace<V: View>(_ content: V) {
        host.rootView = Self.wrap(content)
        host.view.setNeedsLayout()
    }

    // RenderedText publishes after the layout pass, so a fresh one-shot
    // ImageRenderer can capture the native placeholder. Require actual draws.
    func settle(_ label: String, ready: () -> Bool = { true }) -> TextPixels {
        let deadline = Date().addingTimeInterval(2)
        var previous: TextPixels?
        repeat {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.035))
            host.view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds, format: format).image {
                host.view.layer.render(in: $0.cgContext)
            }
            let pixels = TextPixels(image)
            if let previous, pixels == previous, ready() { return pixels }
            previous = pixels
        } while Date() < deadline
        preconditionFailure("TextRenderer did not settle: \(label)")
    }

    func detach() { host.view.removeFromSuperview() }
}

extension SwiftUIClient {
    @MainActor
    static func verifyTextRenderer() {
        let font = Font.system(size: 22, design: .monospaced)
        let text = Text(verbatim: "ABCDE").font(font).foregroundColor(.black)
        let recorder = RenderRecorder()
        let host = HostedTextProbe(text.textRenderer(DefaultTextProbe(recorder: recorder)))
        defer { host.detach() }

        let baseline = host.settle("default draw") { recorder.count > 0 }
        precondition(baseline.ink > 30 && recorder.latest?.lines.count == 1)
        precondition(recorder.latest?.glyphs.map(\.offset) == [0, 1, 2, 3, 4])
        precondition(recorder.latest?.truncated == false)
        host.replace(text)
        let native = host.settle("native Text")
        precondition(native.ink > 30 && baseline.overlap(native) * 2 > native.ink)
        precondition(abs(Double(baseline.ink) / Double(native.ink) - 1) < 0.35)

        func render(_ mode: RenderMode, alpha: Double = 1, invalid: Bool = false,
                    padding: EdgeInsets = EdgeInsets()) -> TextPixels {
            let before = recorder.count
            host.replace(text.textRenderer(TextProbe(recorder: recorder, mode: mode,
                                                      alpha: alpha, invalidSize: invalid, padding: padding)))
            return host.settle("draw \(mode)") { recorder.count > before }
        }
        let line = render(.line)
        let run = render(.run)
        let slices = render(.slices)
        precondition(line.ink > 30)
        let budget = max(4, line.ink / 20)  // Same Core Text path, narrow edge tolerance.
        precondition(line.difference(run) <= budget && line.difference(slices) <= budget)
        precondition(render(.blank).ink == 0, "Native text leaks below empty custom drawing")
        let quarter = render(.opacity, alpha: 0.25)
        let half = render(.opacity, alpha: 0.5)
        precondition(quarter.darkness > 0 && quarter.darkness < half.darkness &&
                     half.darkness < line.darkness * 0.85)
        precondition(render(.shifted).difference(line) > budget)
        let sample = recorder.measurements
        precondition(!sample.isEmpty && sample.allSatisfy { $0.width.isFinite && $0.height.isFinite })
        precondition(sample.count % 3 == 0)
        for offset in stride(from: 0, to: sample.count, by: 3) {
            precondition(sample[offset + 2].width <= sample[offset + 1].width + 1)
        }
        precondition(render(.line, invalid: true).difference(line) <= budget)
        let padded = render(.line, padding: EdgeInsets(top: 6, leading: 8, bottom: 4, trailing: 2))
        precondition(padded.ink > 30 && abs(padded.ink - line.ink) <= max(4, line.ink / 10))

        let colorText = (Text(verbatim: "A").foregroundColor(.red) +
                         Text(verbatim: "B").foregroundColor(.blue)).font(font)
        let beforeColor = recorder.count
        host.replace(colorText.textRenderer(TextProbe(recorder: recorder, mode: .run)))
        let colored = host.settle("foreground colors") { recorder.count > beforeColor }
        precondition(colored.colorPixels(0) > 6 && colored.colorPixels(2) > 6)
        print("SWIFTUI_TEXT_DRAW_PASS default=nonblank line=run,slices hidden=true opacity=ordered colors=red,blue proxy=finite invalid=native")

        let tags = RenderRecorder()
        func tagged(_ value: Int) -> some View {
            let middle = Text(verbatim: "B") +
                Text(verbatim: "C").bold().foregroundColor(.red)
                    .customAttribute(RenderTag(value: value))
                    .customAttribute(RenderDetail(value: "inner")) +
                Text(verbatim: "D")
            let marked = (Text(verbatim: "A") +
                          middle.customAttribute(RenderTag(value: 1)) +
                          Text(verbatim: "E")).font(font)
            return marked.textRenderer(TextProbe(recorder: tags, mode: .slices))
                .onAppear { tags.appeared() }
        }
        func expected(_ value: Int) -> Bool {
            tags.latest?.glyphs.map(\.offset) == [0, 1, 2, 3, 4] &&
                tags.latest?.glyphs.map(\.tag) == [nil, 1, value, 1, nil] &&
                tags.latest?.glyphs.map(\.detail) == [nil, nil, "inner", nil, nil]
        }
        host.replace(tagged(2))
        precondition(host.settle("nested attributes") { expected(2) }.ink > 30)
        let before = tags.count
        host.replace(tagged(7))
        _ = host.settle("attribute-only change") { tags.count > before && expected(7) }
        host.replace(tagged(8))
        host.replace(tagged(9))
        _ = host.settle("coalesced attribute updates") { expected(9) }
        precondition(tags.appearanceCount == 1)
        print("SWIFTUI_TEXT_ATTRIBUTES_PASS nested=outer,inner,outer independent=true offsets=0,1,2,3,4 updates=2,7,9 appearances=1")

        // A two-line, hard-break tail truncation has a known first-line start
        // and a distinct second-line attribute. Ignore the synthetic final
        // ellipsis itself, whose index does not identify an ordinary glyph.
        let wrapped = (Text(verbatim: "ABCD\n").customAttribute(RenderTag(value: 1)) +
                       Text(verbatim: "WXYZ WXYZ WXYZ WXYZ").customAttribute(RenderTag(value: 2))).font(font)
        let wrap = RenderRecorder()
        host.replace(wrapped.textRenderer(TextProbe(recorder: wrap, mode: .line))
                     .lineSpacing(5).lineLimit(2).truncationMode(.tail).frame(width: 110, alignment: .leading))
        precondition(host.settle("wrapped tail truncation") {
            wrap.latest?.lines.count == 2 && wrap.latest?.truncated == true
        }.ink > 30)
        let lines = wrap.latest!.lines
        precondition(lines[0].origin.y < lines[1].origin.y)
        let first = lines[0].glyphs
        let retained = Array(lines[1].glyphs.dropLast())
        precondition(first.count >= 4 && first.allSatisfy { $0.tag == 1 })
        precondition(!retained.isEmpty && retained.allSatisfy { $0.tag == 2 })
        let firstMax = first.map(\.offset).max()!
        precondition(retained.allSatisfy { $0.offset >= 5 && $0.offset > firstMax },
                     "Wrapped truncation reset source character indices")

        let unicodeProbe = RenderRecorder()
        let mixed = Text(verbatim: "office e\u{301} אבג").font(font)
        host.replace(mixed.textRenderer(TextProbe(recorder: unicodeProbe, mode: .slices)))
        precondition(host.settle("mixed direction") { unicodeProbe.count > 0 }.ink > 30)
        precondition(unicodeProbe.latest?.glyphs.contains(where: { $0.rtl }) == true)
        precondition(unicodeProbe.latest?.glyphs.contains(where: { !$0.rtl }) == true)
        print("SWIFTUI_TEXT_LAYOUT_PASS collections=all wrappedIndices=absolute truncation=tail baselines=increasing direction=mixed")

        let anchorProbe = RenderRecorder(), left = RenderRecorder(), right = RenderRecorder()
        func anchored(_ rightText: String) -> some View {
            HStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { i in
                    Text(verbatim: i == 0 ? "A" : rightText).font(font)
                        .textRenderer(TextProbe(recorder: i == 0 ? left : right, mode: .line))
                }
            }
            .overlayPreferenceValue(Text.LayoutKey.self) { values in
                GeometryReader { proxy in anchorProbe.recordAnchors(values, proxy: proxy) }
            }
        }
        precondition(Text.LayoutKey.defaultValue.isEmpty)
        host.replace(anchored("B"))
        _ = host.settle("layout anchors") { anchorProbe.anchors.count == 2 }
        precondition(anchorProbe.anchors[0] != anchorProbe.anchors[1])
        host.replace(anchored("BB"))
        _ = host.settle("updated second layout") {
            anchorProbe.anchors.count == 2 && right.latest?.glyphs.count == 2
        }
        precondition(left.latest?.glyphs.count == 1)

        let fallback = RenderRecorder()
        let block = Color.blue.frame(width: 21, height: 17)
        host.replace(block)
        let plain = host.settle("native fallback reference")
        host.replace(block.textRenderer(TextProbe(recorder: fallback, mode: .blank, invalidSize: true)))
        precondition(host.settle("unsupported nontext fallback") == plain)
        precondition(fallback.count == 0 && fallback.measurements.isEmpty)
        print("SWIFTUI_TEXT_ANCHORS_PASS preference=2 siblings=distinct update=1,2 fallback=pixels")
    }
}


// The next-phase regression exercises public mutable RunSlice fields from an
// actual hosted Text layout. Invalid-range semantics are OmniKit's existing
// defensive contract, not a claim about undefined native client mutations.
@inline(never)
private func replaceSliceValue<T>(_ value: inout T, with replacement: T) {
    value = replacement
}

private struct RunSliceInvariantProbe: TextRenderer {
    let recorder: RenderRecorder

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        recorder.record(layout)
        let runs = layout.flatMap { Array($0) }
        guard let long = runs.first(where: { $0[RenderTag.self]?.value == 31 }),
              let short = runs.first(where: { $0[RenderTag.self]?.value == 32 }) else {
            preconditionFailure("Expected two separately tagged glyph runs")
        }
        precondition(long.count >= 4 && short.count == 1)

        let end = long.endIndex
        let empty = Text.Layout.RunSlice(run: long, indices: end..<end)
        var high = long[long.indices]
        // Exercise the SDK's public mutation accessor, not internal glyphRange.
        replaceSliceValue(&high.indices, with: (end + 1)..<(end + 3))
        precondition(high.indices == end..<end && high == empty)
        precondition(high.isEmpty && high.count == 0 && Array(high).isEmpty)
        precondition(high.characterIndices.isEmpty && high.typographicBounds.width == 0)

        var low = long[long.indices]
        low.indices = -4..<(-2)
        precondition(low.indices == 0..<0 && low.isEmpty && Array(low).isEmpty)

        var partial = long[long.indices]
        partial.indices = -2..<2
        precondition(partial.indices == 0..<2 && partial.count == 2)
        precondition(partial.characterIndices == Array(long.characterIndices.prefix(2)))
        precondition(partial.flatMap(\.characterIndices) == partial.characterIndices)

        var tail = long[long.indices]
        tail.indices = (end - 1)..<(end + 5)
        precondition(tail.indices == (end - 1)..<end && tail.count == 1)
        precondition(tail.characterIndices == [long.characterIndices.last!])

        // Both property assignment and inout mutation also normalize a
        // previously valid range when the client replaces the underlying run.
        replaceSliceValue(&partial.run, with: short)
        precondition(partial.indices == 0..<1 && partial.count == 1)
        precondition(partial.characterIndices == short.characterIndices)
        precondition(partial == short[short.indices])
        tail.run = short
        precondition(tail.indices == short.endIndex..<short.endIndex)
        precondition(tail.isEmpty && tail.characterIndices.isEmpty && Array(tail).isEmpty)

        // These empty slices must add no pixels to the normal drawing.
        context.draw(high)
        context.draw(low)
        context.draw(tail)
        for line in layout { context.draw(line) }
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyTextRendererNextPhase() {
        let font = Font.system(size: 22, design: .monospaced)
        let text = (Text(verbatim: "ABCD").foregroundColor(.black).customAttribute(RenderTag(value: 31)) +
                    Text(verbatim: "E").foregroundColor(.red).customAttribute(RenderTag(value: 32))).font(font)
        let sliceProbe = RenderRecorder()
        let host = HostedTextProbe(text.textRenderer(RunSliceInvariantProbe(recorder: sliceProbe)))
        defer { host.detach() }
        let checked = host.settle("public RunSlice mutation") { sliceProbe.count > 0 }
        precondition(checked.ink > 30 && checked.colorPixels(0) > 6)
        precondition(sliceProbe.latest?.glyphs.map(\.tag) == [31, 31, 31, 31, 32])
        precondition(sliceProbe.latest?.glyphs.map(\.offset) == [0, 1, 2, 3, 4])
        let referenceProbe = RenderRecorder()
        host.replace(text.textRenderer(TextProbe(recorder: referenceProbe, mode: .line)))
        let line = host.settle("normal glyph reference") { referenceProbe.count > 0 }
        precondition(line.ink > 30 && checked.difference(line) <= max(4, line.ink / 20))
        print("SWIFTUI_TEXT_RUNSLICE_PUBLIC_PASS invalid=empty partial=clamped replacement=clamped iteration=consistent pixels=equal")

        // Embedded native images may use Core Text attachment/run-delegate
        // metrics without glyph pixels. Until a renderer can preserve those
        // payloads, the entire resolved Text must keep its native drawing.
        precondition(UIImage(systemName: "star.fill") != nil)
        let inline = (Text(verbatim: "A").foregroundColor(.black) +
                      Text(Image(systemName: "star.fill")).foregroundColor(.blue) +
                      Text(verbatim: "B").foregroundColor(.black)).font(font)
        host.replace(inline)
        let nativeAttachment = host.settle("native inline symbol")
        precondition(nativeAttachment.ink > 30 && nativeAttachment.colorPixels(2) > 6,
                     "Native inline symbol not visible; cannot verify attachment fallback")

        // The private SwiftUI payload for a symbol can represent either a
        // genuine attachment or a drawable font glyph. The visual test must
        // distinguish these paths without treating an absent symbol as pass.
        let attachmentProbe = RenderRecorder()
        host.replace(inline.textRenderer(TextProbe(recorder: attachmentProbe, mode: .line)))
        let settleAfter = Date().addingTimeInterval(0.25)
        let renderedAttachment = host.settle("inline symbol pass-through") { Date() >= settleAfter }
        let nativeRoute = attachmentProbe.count == 0
        func blueOverlap(_ lhs: TextPixels, _ rhs: TextPixels) -> Int {
            precondition(lhs.width == rhs.width && lhs.height == rhs.height)
            func blue(_ pixels: [UInt8], _ i: Int) -> Bool {
                Int(pixels[i + 2]) >= Int(pixels[i]) + 35 &&
                    Int(pixels[i + 2]) >= Int(pixels[i + 1]) + 35
            }
            return stride(from: 0, to: lhs.rgba.count, by: 4).filter {
                blue(lhs.rgba, $0) && blue(rhs.rgba, $0)
            }.count
        }
        if nativeRoute {
            precondition(renderedAttachment == nativeAttachment && attachmentProbe.measurements.isEmpty,
                         "Unsupported attachment must preserve native pixels and not invoke renderer sizing")
        } else {
            let blue = nativeAttachment.colorPixels(2)
            precondition(renderedAttachment.colorPixels(2) >= max(6, blue / 2) &&
                         blueOverlap(renderedAttachment, nativeAttachment) >= max(4, blue / 2) &&
                         renderedAttachment.overlap(nativeAttachment) * 2 > nativeAttachment.ink,
                         "Drawable-symbol route lost image pixels or placed the glyph incorrectly")
        }

        // A blank renderer cannot masquerade as success. The native fallback
        // still shows its image; a glyph-supported symbol is actually hidden.
        let blankProbe = RenderRecorder()
        host.replace(inline.textRenderer(TextProbe(recorder: blankProbe, mode: .blank)))
        if nativeRoute {
            let blankAfter = Date().addingTimeInterval(0.25)
            let blank = host.settle("inline symbol fallback") { Date() >= blankAfter }
            precondition(blank == nativeAttachment && blankProbe.count == 0 && blankProbe.measurements.isEmpty)
            precondition(attachmentProbe.count == 0 && attachmentProbe.measurements.isEmpty)
        } else {
            let blank = host.settle("drawable symbol blank renderer") { blankProbe.count > 0 }
            precondition(blank.ink == 0 && !blankProbe.measurements.isEmpty,
                         "Glyph-supported Text leaked native pixels underneath blank renderer")
        }

        let beforeOrdinary = blankProbe.count
        host.replace(Text(verbatim: "AB").font(font).foregroundColor(.black)
                     .textRenderer(TextProbe(recorder: blankProbe, mode: .line)))
        precondition(host.settle("ordinary Text after inline image") { blankProbe.count > beforeOrdinary }.ink > 20)
        precondition(!blankProbe.measurements.isEmpty)
        let route = nativeRoute ? "route=native preserved=true draw=skipped" : "route=glyph preserved=true draw=active"
        print("SWIFTUI_TEXT_INLINE_IMAGE_PASS native=image \(route) ordinary=drawn")
    }
}

// Public-client directional displayPadding acceptance. The independent
// provider-direct fixture tests the same contract without modern inline API;
// this one reaches it only through the public .textRenderer modifier.
// Compare shaped geometry independently of rasterization. No pixel tolerance
// can hide a changed line/run/slice, index ordering, or bidi direction.
private struct PublicPaddingGeometry: Equatable {
    let lineBounds: [Text.Layout.TypographicBounds]
    let runBounds: [Text.Layout.TypographicBounds]
    let glyphBounds: [Text.Layout.TypographicBounds]
    let glyphOffsets: [Int]
    let directions: [Bool]
    let truncated: Bool

    init(_ layout: Text.Layout) {
        lineBounds = layout.map(\.typographicBounds)
        let runs = layout.flatMap { Array($0) }
        runBounds = runs.map(\.typographicBounds)
        glyphBounds = runs.flatMap { run in run.map(\.typographicBounds) }
        let indices = runs.flatMap(\.characterIndices)
        if let base = indices.first { glyphOffsets = indices.map { base.distance(to: $0) } }
        else { glyphOffsets = [] }
        directions = runs.map { $0.layoutDirection == .rightToLeft }
        truncated = layout.isTruncated
    }
}

private final class PublicPaddingDrawCounter {
    private let lock = NSLock()
    private var draws = 0
    private var latest: PublicPaddingGeometry?
    var count: Int { lock.lock(); defer { lock.unlock() }; return draws }
    var geometry: PublicPaddingGeometry? { lock.lock(); defer { lock.unlock() }; return latest }
    func record(_ layout: Text.Layout) {
        let geometry = PublicPaddingGeometry(layout)
        lock.lock(); defer { lock.unlock() }
        draws += 1
        latest = geometry
    }
}

private func publicPaddingAxisMarkers(_ context: GraphicsContext) {
    context.fill(Path(CGRect(x: 1, y: 1, width: 4, height: 4)),
                 with: .color(Color(red: 1, green: 0, blue: 0)))
    context.fill(Path(CGRect(x: 9, y: 1, width: 4, height: 4)),
                 with: .color(Color(red: 0, green: 0, blue: 1)))
}

private struct PublicPaddingProbe: TextRenderer {
    let displayPadding: EdgeInsets
    let recorder: PublicPaddingDrawCounter
    var glyphShift: CGFloat = 0
    var glyphOpacity: Double = 1

    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        text.sizeThatFits(proposal)
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard !layout.isEmpty else { return }
        // Negative controls move/fade only the glyphs. The layout snapshot and
        // physical red/blue origin markers must remain unchanged.
        if glyphShift == 0 && glyphOpacity == 1 {
            for line in layout { context.draw(line) }
        } else {
            var glyphContext = context
            glyphContext.translateBy(x: glyphShift, y: 0)
            glyphContext.opacity *= glyphOpacity
            for line in layout { glyphContext.draw(line) }
        }
        publicPaddingAxisMarkers(context)
        recorder.record(layout)
    }
}

// UIGraphics captures at scale 1. Treat antialias coverage as darkness,
// not a binary changed-pixel count (many edge pixels can vary together).
private struct PaddingInkGeometry {
    var count = 0
    var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
    var mass = 0.0, sumX = 0.0, sumY = 0.0
    mutating func add(x: Int, y: Int, darkness: Double) {
        count += 1
        minX = min(minX, x); minY = min(minY, y)
        maxX = max(maxX, x); maxY = max(maxY, y)
        mass += darkness
        sumX += Double(x) * darkness; sumY += Double(y) * darkness
    }
    var centerX: Double { sumX / mass }
    var centerY: Double { sumY / mass }
    func edgesNear(_ other: Self) -> Bool {
        count > 0 && other.count > 0 &&
            abs(minX - other.minX) <= 1 && abs(minY - other.minY) <= 1 &&
            abs(maxX - other.maxX) <= 1 && abs(maxY - other.maxY) <= 1
    }
    func centroidNear(_ other: Self) -> Bool {
        mass > 0 && other.mass > 0 &&
            abs(centerX - other.centerX) <= 0.5 && abs(centerY - other.centerY) <= 0.5
    }
}

private struct PaddingGlyphComparison {
    var before = PaddingInkGeometry(), after = PaddingInkGeometry()
    var beforeCore = PaddingInkGeometry(), afterCore = PaddingInkGeometry()
    var coreOverlap = 0
    var weightOverlap = 0.0

    // Nonempty core, at least 90% coincident core coverage and weighted
    // coverage at ORIGINAL pixel locations, 5% mass drift, every bbox edge
    // within 1 pixel and half-pixel centroid stability. No image alignment
    // or search for a shifted match is allowed. The mass gate separately
    // rejects opacity changes even when shapes/centroids agree.
    var coreRatio: Double { Double(coreOverlap) / Double(max(1, max(beforeCore.count, afterCore.count))) }
    var weightRatio: Double { weightOverlap / max(1, max(before.mass, after.mass)) }
    var massRatio: Double { min(before.mass, after.mass) / max(1, max(before.mass, after.mass)) }
    var stable: Bool {
        beforeCore.count > 25 && afterCore.count > 25 &&
            coreRatio >= 0.90 && weightRatio >= 0.90 && massRatio >= 0.95 &&
            before.edgesNear(after) && beforeCore.edgesNear(afterCore) &&
            before.centroidNear(after) && beforeCore.centroidNear(afterCore)
    }
    var summary: String {
        String(format: "core=%.3f coverage=%.3f mass=%.3f centroidDelta=%.3f,%.3f bbox=%@ coreBBox=%@",
               coreRatio, weightRatio, massRatio,
               after.centerX - before.centerX, after.centerY - before.centerY,
               before.edgesNear(after) ? "stable" : "changed",
               beforeCore.edgesNear(afterCore) ? "stable" : "changed")
    }
}

private extension TextPixels {
    // Opaque chromatic marks locate the drawing axes independently of any
    // glyph shaping or bidi direction, while black ink proves real text.
    func paddingMarkerCenter(_ channel: Int) -> CGPoint {
        let other1 = (channel + 1) % 3, other2 = (channel + 2) % 3
        var count = 0, x = 0, y = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let dominant = Int(rgba[i + channel])
            if dominant > 120 && dominant > Int(rgba[i + other1]) + 60 &&
                dominant > Int(rgba[i + other2]) + 60 {
                count += 1
                x += (i / 4) % width
                y += (i / 4) / width
            }
        }
        precondition(count >= 8, "Missing public padding axis marker")
        return CGPoint(x: CGFloat(x) / CGFloat(count), y: CGFloat(y) / CGFloat(count))
    }
    func paddingGlyphComparison(_ other: Self) -> PaddingGlyphComparison {
        precondition(width == other.width && height == other.height)
        var result = PaddingGlyphComparison()
        func darkness(_ pixels: [UInt8], _ i: Int) -> Double {
            let maximum = Int(max(pixels[i], max(pixels[i + 1], pixels[i + 2])))
            let minimum = Int(min(pixels[i], min(pixels[i + 1], pixels[i + 2])))
            // Exclude the chromatic calibration markers; their independent
            // centers are checked separately. Ignore near-white (<6/255)
            // fringes when defining the whole grayscale ink bounding box.
            return maximum - minimum <= 24 && maximum < 250 ? Double(255 - maximum) : 0
        }
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let x = (i / 4) % width, y = (i / 4) / width
            let a = darkness(rgba, i), b = darkness(other.rgba, i)
            if a > 0 { result.before.add(x: x, y: y, darkness: a) }
            if b > 0 { result.after.add(x: x, y: y, darkness: b) }
            if a > 155 { result.beforeCore.add(x: x, y: y, darkness: a) }
            if b > 155 { result.afterCore.add(x: x, y: y, darkness: b) }
            if a > 155 && b > 155 { result.coreOverlap += 1 }
            result.weightOverlap += min(a, b)
        }
        return result
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyTextRendererDisplayPadding() {
        let leftHeavy = EdgeInsets(top: 6, leading: 18, bottom: 4, trailing: 2)
        let rightHeavy = EdgeInsets(top: 6, leading: 2, bottom: 4, trailing: 18)
        let zero = EdgeInsets()

        func capture<V: View>(_ view: V, direction: LayoutDirection,
                              ready: () -> Bool = { true }) -> TextPixels {
            // Center in a larger fixed rectangle: the extended drawing
            // area cannot be clipped accidentally by HostedTextProbe's edge.
            let content = view.frame(width: 180, height: 100)
                .environment(\.layoutDirection, direction)
            let host = HostedTextProbe(content)
            defer { host.detach() }
            return host.settle("displayPadding \(direction)", ready: ready)
        }
        func canvas(_ padding: EdgeInsets, _ direction: LayoutDirection) -> TextPixels {
            capture(Color.clear.frame(width: 44, height: 26).overlay {
                Canvas { context, _ in publicPaddingAxisMarkers(context) }
                    .padding(EdgeInsets(top: -padding.top, leading: -padding.leading,
                                        bottom: -padding.bottom, trailing: -padding.trailing))
            }, direction: direction)
        }
        func text(_ string: String, _ padding: EdgeInsets, _ direction: LayoutDirection,
                  glyphShift: CGFloat = 0, glyphOpacity: Double = 1) -> (TextPixels, PublicPaddingGeometry) {
            let counter = PublicPaddingDrawCounter()
            let rendered = Text(verbatim: string).font(.system(size: 24, design: .monospaced))
                .foregroundColor(Color(white: 0))
                .textRenderer(PublicPaddingProbe(displayPadding: padding, recorder: counter,
                                                 glyphShift: glyphShift, glyphOpacity: glyphOpacity))
            let pixels = capture(rendered, direction: direction) { counter.count > 0 }
            guard let geometry = counter.geometry else { preconditionFailure("Missing padded text geometry") }
            return (pixels, geometry)
        }
        func log(_ message: String) {
            FileHandle.standardOutput.write(Data((message + "\n").utf8))
        }
        func near(_ actual: CGFloat, _ expected: CGFloat, _ label: String) {
            precondition(abs(actual - expected) <= 1,
                         "\(label): got \(actual), expected \(expected)")
        }
        func checkNativeAxis(_ direction: LayoutDirection) {
            let baseline = canvas(zero, direction)
            let anchor = baseline.paddingMarkerCenter(0)
            precondition(baseline.paddingMarkerCenter(2).x > anchor.x,
                         "Canvas x must increase toward physical right")
            for padding in [leftHeavy, rightHeavy] {
                let extended = canvas(padding, direction)
                let actual = extended.paddingMarkerCenter(0)
                let physicalLeft = direction == .rightToLeft ? padding.trailing : padding.leading
                near(actual.x - anchor.x, -physicalLeft, "Native negative padding physical left")
                near(abs(actual.y - anchor.y), padding.top, "Native negative padding top")
            }
        }
        func checkMarkers(_ baseline: TextPixels, _ padded: TextPixels) {
            for channel in [0, 2] {
                let before = baseline.paddingMarkerCenter(channel)
                let after = padded.paddingMarkerCenter(channel)
                near(after.x, before.x, "Padded public text drawing x origin")
                near(after.y, before.y, "Padded public text drawing y origin")
            }
        }
        var controls = 0
        func checkText(_ string: String, _ direction: LayoutDirection) {
            let (baseline, geometry) = text(string, zero, direction)
            precondition(baseline.paddingGlyphComparison(baseline).stable,
                         "Custom renderer must draw actual black glyphs")
            precondition(baseline.paddingMarkerCenter(2).x > baseline.paddingMarkerCenter(0).x)
            for (name, padding) in [("leadingHeavy", leftHeavy), ("trailingHeavy", rightHeavy)] {
                let (padded, paddedGeometry) = text(string, padding, direction)
                checkMarkers(baseline, padded)
                precondition(paddedGeometry == geometry, "displayPadding changed public layout geometry")
                let comparison = baseline.paddingGlyphComparison(padded)
                let label = "case=\(string == "ABCD" ? "latin" : "hebrew") direction=\(direction) padding=\(name)"
                log("PADDING_GLYPH_STABILITY \(label) \(comparison.summary) stable=\(comparison.stable)")
                precondition(comparison.stable, "displayPadding moved or changed existing glyphs: \(comparison.summary)")

                // Actual renderer mutations, not synthetic bitmap examples:
                // markers and shaped values remain fixed. A one-point shift
                // violates the independent centroid gate even though a
                // one-pixel bbox tolerance permits rasterized edge variation.
                // A strongly faded draw retains the position but loses mass.
                if name == "leadingHeavy" && (direction == .leftToRight || string != "ABCD") {
                    let (shifted, shiftedGeometry) = text(string, padding, direction, glyphShift: 1)
                    let (faded, fadedGeometry) = text(string, padding, direction, glyphOpacity: 0.25)
                    checkMarkers(padded, shifted)
                    checkMarkers(padded, faded)
                    precondition(paddedGeometry == shiftedGeometry && paddedGeometry == fadedGeometry,
                                 "Negative controls changed the shaped geometry")
                    let shift = padded.paddingGlyphComparison(shifted)
                    let fade = padded.paddingGlyphComparison(faded)
                    log("PADDING_GLYPH_NEGATIVE \(label) shift={\(shift.summary)} fade={\(fade.summary)}")
                    precondition(shift.after.mass > 0 && !shift.before.centroidNear(shift.after) &&
                                 abs(shift.after.centerX - shift.before.centerX - 1) <= 0.5 &&
                                 abs(shift.after.centerY - shift.before.centerY) <= 0.5 && !shift.stable,
                                 "One-point glyph-only shift was not drawn or not rejected")
                    precondition(fade.after.mass > 0 && fade.after.mass / fade.before.mass < 0.7 &&
                                 !fade.stable, "Strong glyph-only opacity loss was not drawn or not rejected")
                    controls += 1
                }
            }
        }

        // Test the same Latin glyphs under both environment directions, then
        // a genuinely RTL-shaped string with identical within-direction
        // comparison; no assumption of glyph ordering between directions.
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            checkNativeAxis(direction)
            checkText("ABCD", direction)
        }
        checkText("אבגד", .rightToLeft)
        precondition(controls == 2, "Both Latin and Hebrew negative controls must run")
        log("SWIFTUI_TEXT_DISPLAY_PADDING_ORACLE_PASS shift=1pt-rejected opacity=0.25-rejected cases=2 geometry=exact")
        log("SWIFTUI_TEXT_DISPLAY_PADDING_PUBLIC_PASS canvas=physical RTL=origin-stable LTR=origin-stable glyphs=stable reversed=checked rtl_text=stable")
    }
}
