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
        stride(from: 0, to: rgba.count, by: 4).reduce(0) {
            $0 + 255 - Double(min(rgba[$1], min(rgba[$1 + 1], rgba[$1 + 2])))
        }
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
        return stride(from: 0, to: rgba.count, by: 4).filter {
            Int(rgba[$0 + primary]) >= Int(rgba[$0 + a]) + 35 &&
                Int(rgba[$0 + primary]) >= Int(rgba[$0 + b]) + 35
        }.count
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
