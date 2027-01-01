import Foundation
import SwiftUI
import UIKit

private struct BaselineNativeMetrics: Equatable {
    let size: CGSize
    let first: CGFloat
    let last: CGFloat

    init(_ dimensions: ViewDimensions) {
        size = CGSize(width: dimensions.width, height: dimensions.height)
        // The native SDK accessors are the independent reference, rather
        // than the provider's omnikit_textBaseline bridge or Core Text math.
        first = dimensions[.firstTextBaseline]
        last = dimensions[.lastTextBaseline]
    }
}

private struct BaselinePlacement: Equatable {
    let proposal: CGSize
    let native: BaselineNativeMetrics
    let rendered: BaselineNativeMetrics
}

private struct BaselineLineSnapshot: Equatable {
    let origin: CGPoint
    let typographicOrigin: CGPoint
    let glyphs: Int
}

private struct BaselineLayoutSnapshot: Equatable {
    let lines: [BaselineLineSnapshot]
    let truncated: Bool

    init(_ layout: Text.Layout) {
        lines = layout.map { line in
            BaselineLineSnapshot(origin: line.origin, typographicOrigin: line.typographicBounds.origin,
                                 glyphs: line.reduce(0) { $0 + $1.count })
        }
        truncated = layout.isTruncated
    }

    var glyphs: Int { lines.reduce(0) { $0 + $1.glyphs } }
}

private struct BaselineKeyedSnapshot: Equatable {
    let anchor: CGPoint
    let layout: BaselineLayoutSnapshot
}

private enum BaselineAnchorRole: Equatable { case native, rendered }

private struct BaselineReferenceAnchor {
    let role: BaselineAnchorRole
    let anchor: Anchor<CGPoint>
}

private struct BaselineReferenceAnchorKey: PreferenceKey {
    static var defaultValue: [BaselineReferenceAnchor] { [] }
    static func reduce(value: inout [BaselineReferenceAnchor], nextValue: () -> [BaselineReferenceAnchor]) {
        value.append(contentsOf: nextValue())
    }
}

private struct BaselineAnchorSnapshot: Equatable {
    let role: BaselineAnchorRole
    let point: CGPoint
}

private struct BaselineObservations {
    var placement: BaselinePlacement?
    var draw: BaselineLayoutSnapshot?
    var keyed: [BaselineKeyedSnapshot] = []
    var anchors: [BaselineAnchorSnapshot] = []
}

// Retain scalar values only; no layout subviews, Text.Layout, proxies or
// anchor objects escape the actual native layout/drawing callback.
private final class BaselineObservationLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Int: BaselineObservations] = [:]
    private var appearances = 0

    private func locked<T>(_ action: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }; return action()
    }
    private func update(_ revision: Int, _ action: (inout BaselineObservations) -> Void) {
        locked {
            var value = values[revision] ?? BaselineObservations()
            action(&value)
            values[revision] = value
        }
    }
    func recordPlacement(_ value: BaselinePlacement, revision: Int) {
        update(revision) { $0.placement = value }
    }
    func recordDraw(_ layout: Text.Layout, revision: Int) {
        let value = BaselineLayoutSnapshot(layout)
        update(revision) { $0.draw = value }
    }
    func recordKeyed(_ layouts: [Text.LayoutKey.AnchoredLayout], proxy: GeometryProxy,
                     revision: Int) -> Color {
        let snapshots = layouts.map {
            BaselineKeyedSnapshot(anchor: proxy[$0.origin], layout: BaselineLayoutSnapshot($0.layout))
        }
        update(revision) { $0.keyed = snapshots }
        return .clear
    }
    func recordAnchors(_ anchors: [BaselineReferenceAnchor], proxy: GeometryProxy,
                       revision: Int) -> Color {
        let snapshots = anchors.map { BaselineAnchorSnapshot(role: $0.role, point: proxy[$0.anchor]) }
        update(revision) { $0.anchors = snapshots }
        return .clear
    }
    func appeared() { locked { appearances += 1 } }
    var appearanceCount: Int { locked { appearances } }
    func snapshot(_ revision: Int) -> BaselineObservations {
        locked { values[revision] ?? BaselineObservations() }
    }
}

private struct BaselineCase {
    let revision: Int
    let label: String
    let text: String
    let width: CGFloat
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let lineLimit: Int?
    let lineCount: Int
    let truncated: Bool
}

private struct PublicBaselinePairLayout: Layout {
    let width: CGFloat
    let revision: Int
    let log: BaselineObservationLog
    private let gap: CGFloat = 18

    private func metrics(_ subviews: Subviews) -> BaselinePlacement {
        precondition(subviews.count == 4, "Expected two actual text children and two native guide marks")
        let requested = ProposedViewSize(width: width, height: nil)
        let allocated = subviews[1].sizeThatFits(requested)
        let exact = ProposedViewSize(allocated)
        // Both actual siblings are measured under the IDENTICAL proposal
        // used for their placement. Compare this with the resulting dimensions
        // before relying on any baseline equality.
        return BaselinePlacement(proposal: allocated,
            native: BaselineNativeMetrics(subviews[0].dimensions(in: exact)),
            rendered: BaselineNativeMetrics(subviews[1].dimensions(in: exact)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let pair = metrics(subviews)
        return CGSize(width: pair.native.size.width + gap + pair.rendered.size.width,
                      height: max(pair.native.size.height, pair.rendered.size.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let pair = metrics(subviews)
        let exact = ProposedViewSize(pair.proposal)
        let origin = bounds.origin
        subviews[0].place(at: origin, anchor: .topLeading, proposal: exact)
        subviews[1].place(at: CGPoint(x: origin.x + pair.native.size.width + gap, y: origin.y),
                          anchor: .topLeading, proposal: exact)
        // Native reference marks are positioned by public SwiftUI Layout
        // using the actual first and last Text baseline guides. The custom
        // renderer draws equivalent marks from its independent line origins.
        let mark = ProposedViewSize(width: 4, height: 3)
        subviews[2].place(at: CGPoint(x: origin.x + 1, y: origin.y + pair.native.first - 1),
                          anchor: .topLeading, proposal: mark)
        subviews[3].place(at: CGPoint(x: origin.x + 9, y: origin.y + pair.native.last - 1),
                          anchor: .topLeading, proposal: mark)
        log.recordPlacement(pair, revision: revision)
    }
}

private struct PublicTextBaselineRenderer: TextRenderer {
    let revision: Int
    let log: BaselineObservationLog
    var displayPadding: EdgeInsets { EdgeInsets() }

    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        text.sizeThatFits(proposal)
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard let first = layout.first, let last = layout.last else { return }
        for line in layout { context.draw(line) }
        context.fill(Path(CGRect(x: 1, y: first.typographicBounds.origin.y - 1, width: 4, height: 3)),
                     with: .color(Color(red: 1, green: 0, blue: 0)))
        context.fill(Path(CGRect(x: 9, y: last.typographicBounds.origin.y - 1, width: 4, height: 3)),
                     with: .color(Color(red: 0, green: 0, blue: 1)))
        log.recordDraw(layout, revision: revision)
    }
}

private struct BaselinePixelCapture: Equatable {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init(_ image: UIImage) {
        let source = image.cgImage!
        width = source.width; height = source.height
        var rgba = [UInt8](repeating: 0, count: source.width * source.height * 4)
        rgba.withUnsafeMutableBytes { raw in
            let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            let copy = CGContext(data: raw.baseAddress, width: source.width, height: source.height,
                                 bitsPerComponent: 8, bytesPerRow: source.width * 4,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: flags)!
            copy.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(source.width), height: CGFloat(source.height)))
        }
        bytes = rgba
    }

    func markerY(channel: Int, right: Bool, split: CGFloat) -> CGFloat? {
        let other1 = (channel + 1) % 3, other2 = (channel + 2) % 3
        var count = 0, y = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let x = CGFloat((i / 4) % width)
            guard (x >= split) == right else { continue }
            let dominant = Int(bytes[i + channel])
            if dominant > 120 && dominant > Int(bytes[i + other1]) + 60 &&
                dominant > Int(bytes[i + other2]) + 60 {
                count += 1; y += (i / 4) / width
            }
        }
        guard count >= 6 else { return nil }
        return CGFloat(y) / CGFloat(count)
    }

    func rightBlackInk(split: CGFloat) -> Int {
        stride(from: 0, to: bytes.count, by: 4).filter { i in
            CGFloat((i / 4) % width) >= split &&
                bytes[i] < 100 && bytes[i + 1] < 100 && bytes[i + 2] < 100
        }.count
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyTextBaselinePublic() {
        let log = BaselineObservationLog()
        let cases = [
            BaselineCase(revision: 1, label: "single", text: "Agj", width: 135, fontSize: 22,
                         lineSpacing: 0, lineLimit: nil, lineCount: 1, truncated: false),
            BaselineCase(revision: 2, label: "hard multiline", text: "Agj\nWxY", width: 150, fontSize: 24,
                         lineSpacing: 3, lineLimit: nil, lineCount: 2, truncated: false),
            BaselineCase(revision: 3, label: "mounted font/spacing update", text: "Agj\nWxY",
                         width: 150, fontSize: 30, lineSpacing: 10, lineLimit: nil, lineCount: 2, truncated: false),
            BaselineCase(revision: 4, label: "wrapped tail limit",
                         text: "ABCD EFGH IJKL MNOP QRST UVWX YZAB CDEF GHIJ KLMN OPQR",
                         width: 95, fontSize: 20, lineSpacing: 5, lineLimit: 2, lineCount: 2, truncated: true),
        ]

        func fixture(_ item: BaselineCase) -> some View {
            let text = Text(verbatim: item.text)
                .font(.system(size: item.fontSize, design: .monospaced))
                .foregroundColor(Color(white: 0))
            return PublicBaselinePairLayout(width: item.width, revision: item.revision, log: log) {
                text.lineSpacing(item.lineSpacing).lineLimit(item.lineLimit).truncationMode(.tail)
                    .anchorPreference(key: BaselineReferenceAnchorKey.self, value: .topLeading) {
                        [BaselineReferenceAnchor(role: .native, anchor: $0)]
                    }
                text.textRenderer(PublicTextBaselineRenderer(revision: item.revision, log: log))
                    .lineSpacing(item.lineSpacing).lineLimit(item.lineLimit).truncationMode(.tail)
                    .anchorPreference(key: BaselineReferenceAnchorKey.self, value: .topLeading) {
                        [BaselineReferenceAnchor(role: .rendered, anchor: $0)]
                    }
                    .onAppear { log.appeared() }
                Color(red: 1, green: 0, blue: 0).frame(width: 4, height: 3)
                Color(red: 0, green: 0, blue: 1).frame(width: 4, height: 3)
            }
            .overlayPreferenceValue(Text.LayoutKey.self) { values in
                GeometryReader { proxy in log.recordKeyed(values, proxy: proxy, revision: item.revision) }
            }
            .overlayPreferenceValue(BaselineReferenceAnchorKey.self) { values in
                GeometryReader { proxy in log.recordAnchors(values, proxy: proxy, revision: item.revision) }
            }
            .frame(width: 340, height: 200, alignment: .topLeading)
            .background(Color(white: 1))
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.colorScheme, .light)
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 200))
        let host = UIHostingController(rootView: fixture(cases[0]))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.backgroundColor = .white
        defer { host.view.removeFromSuperview() }
        precondition(host.view.window === window)

        // Captures use exactly 1 physical pixel per point; allow one pixel
        // of alignment/rounding difference rather than requiring exact bytes
        // between a native text draw and the renderer's Core Text path.
        let tolerance: CGFloat = 1
        func near(_ a: CGFloat, _ b: CGFloat, _ message: String) {
            precondition(a.isFinite && b.isFinite && abs(a - b) <= tolerance,
                         "\(message): actual=\(a), native=\(b)")
        }
        func nearSize(_ a: CGSize, _ b: CGSize, _ message: String) {
            near(a.width, b.width, message + " width")
            near(a.height, b.height, message + " height")
        }

        var priorDraw: BaselineLayoutSnapshot?
        var priorNative: BaselineNativeMetrics?
        var priorAppearances = 0

        for item in cases {
            if item.revision != 1 {
                host.rootView = fixture(item)
                host.view.setNeedsLayout()
            }
            var previousPixels: BaselinePixelCapture?
            var final: (BaselineObservations, BaselinePixelCapture)?
            let deadline = ProcessInfo.processInfo.systemUptime + 3
            repeat {
                host.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.035))
                host.view.layoutIfNeeded()
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1; format.preferredRange = .standard
                let image = UIGraphicsImageRenderer(bounds: host.view.bounds, format: format).image {
                    host.view.layer.render(in: $0.cgContext)
                }
                let pixels = BaselinePixelCapture(image)
                let value = log.snapshot(item.revision)
                let changed = item.revision != 3 || (value.draw != nil && value.draw != priorDraw)
                // Do not wait on baseline equality itself; a stable coherent
                // wrong baseline is a semantic test failure, not a timeout.
                if let draw = value.draw, let pair = value.placement, value.keyed.count == 1,
                   value.anchors.count == 2, draw.lines.count == item.lineCount,
                   draw.truncated == item.truncated, draw.glyphs > 0,
                   value.keyed[0].layout == draw, changed, previousPixels == pixels,
                   let nativeAnchor = value.anchors.first(where: { $0.role == .native })?.point,
                   let renderedAnchor = value.anchors.first(where: { $0.role == .rendered })?.point {
                    let split = (nativeAnchor.x + pair.native.size.width + renderedAnchor.x) / 2
                    if pixels.markerY(channel: 0, right: false, split: split) != nil &&
                        pixels.markerY(channel: 0, right: true, split: split) != nil &&
                        pixels.markerY(channel: 2, right: false, split: split) != nil &&
                        pixels.markerY(channel: 2, right: true, split: split) != nil &&
                        pixels.rightBlackInk(split: split) > 20 {
                        final = (value, pixels)
                        break
                    }
                }
                previousPixels = pixels
            } while ProcessInfo.processInfo.systemUptime < deadline

            guard let (value, pixels) = final, let pair = value.placement, let draw = value.draw,
                  let first = draw.lines.first, let last = draw.lines.last,
                  let nativeAnchor = value.anchors.first(where: { $0.role == .native })?.point,
                  let renderedAnchor = value.anchors.first(where: { $0.role == .rendered })?.point else {
                preconditionFailure("Baseline fixture \(item.label) did not publish coherent actual layout/draw/anchor snapshots")
            }

            // identical placement proposal, passthrough renderer, independent
            // native sibling actual dimensions; don't compare mismatched sizes.
            nearSize(pair.native.size, pair.proposal, "\(item.label) native actual proposal")
            nearSize(pair.rendered.size, pair.proposal, "\(item.label) rendered actual proposal")
            precondition(pair.native.first > 0 && pair.native.last <= pair.native.size.height + tolerance)
            if !item.truncated {
                precondition(pair.native.last < pair.native.size.height - 0.5,
                             "Inconclusive: native text guide fell back to the bottom edge")
            }
            if item.lineCount == 1 {
                near(pair.native.first, pair.native.last, "\(item.label) native single-line guide")
            } else {
                precondition(pair.native.last > pair.native.first + 1, "Expected distinct native multi-line baselines")
            }

            // Public Text.Layout.TypographicBounds.origin is the left edge
            // of the element's baseline relative to the text view.
            near(first.typographicOrigin.y, pair.native.first, "\(item.label) first line origin")
            near(last.typographicOrigin.y, pair.native.last, "\(item.label) last line origin")
            near(pair.rendered.first, pair.native.first, "\(item.label) passthrough first guide")
            near(pair.rendered.last, pair.native.last, "\(item.label) passthrough last guide")
            precondition(draw.lines.allSatisfy { $0.origin == $0.typographicOrigin })
            precondition(zip(draw.lines, draw.lines.dropFirst()).allSatisfy { $0.origin.y < $1.origin.y })

            // Provider preference and external native reference resolve in
            // the same parent geometry. Also check the absolute parent
            // baseline coordinates, not just distinct sibling anchors.
            let keyed = value.keyed[0]
            near(keyed.anchor.x, renderedAnchor.x, "\(item.label) anchor x")
            near(keyed.anchor.y, renderedAnchor.y, "\(item.label) anchor y")
            near(renderedAnchor.x - nativeAnchor.x, pair.native.size.width + 18, "\(item.label) sibling placement x")
            near(renderedAnchor.y, nativeAnchor.y, "\(item.label) sibling top alignment")
            near(keyed.anchor.y + first.typographicOrigin.y, nativeAnchor.y + pair.native.first,
                 "\(item.label) anchored first baseline")
            near(keyed.anchor.y + last.typographicOrigin.y, nativeAnchor.y + pair.native.last,
                 "\(item.label) anchored last baseline")

            // Actual pixels independently witness both guide/draw baselines;
            // comparing marker y between siblings avoids any bitmap y-axis
            // convention assumption. Black ink on the rendered side ensures
            // the fixture is not merely two colored markers.
            let split = (nativeAnchor.x + pair.native.size.width + renderedAnchor.x) / 2
            guard let nativeRed = pixels.markerY(channel: 0, right: false, split: split),
                  let renderedRed = pixels.markerY(channel: 0, right: true, split: split),
                  let nativeBlue = pixels.markerY(channel: 2, right: false, split: split),
                  let renderedBlue = pixels.markerY(channel: 2, right: true, split: split) else {
                preconditionFailure("\(item.label) actual native/renderer guide marks missing")
            }
            near(renderedRed, nativeRed, "\(item.label) first baseline pixel centroid")
            near(renderedBlue, nativeBlue, "\(item.label) last baseline pixel centroid")
            precondition(pixels.rightBlackInk(split: split) > 20, "\(item.label) rendered text ink missing")

            if item.revision == 3, let priorNative {
                precondition(log.appearanceCount == priorAppearances, "Font/spacing update recreated mounted renderer")
                precondition(pair.native.last - pair.native.first > priorNative.last - priorNative.first + 2,
                             "Native font/spacing update did not change reference baseline separation")
            }
            priorDraw = draw
            priorNative = pair.native
            priorAppearances = log.appearanceCount
        }
        print("SWIFTUI_TEXT_BASELINE_NATIVE_PASS single=first,last multiline=first,last update=font,spacing truncated=first,last guides=preserved pixels=aligned")
        print("SWIFTUI_TEXT_LAYOUTKEY_NATIVE_PASS anchor=reference layout=draw anchored=baselines update=fresh")
    }
}
