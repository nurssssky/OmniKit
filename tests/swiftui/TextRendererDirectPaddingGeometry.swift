import Foundation
import UIKit
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

// Direct source-linked owned fixture; intentionally not a modern ABI or
// host-only test. Use the actual provider modifier in its own SwiftUI module.
private final class PaddingDrawRecorder {
    private let lock = NSLock()
    private var draws = 0
    var count: Int { lock.lock(); defer { lock.unlock() }; return draws }
    func record() { lock.lock(); draws += 1; lock.unlock() }
}

private func paddingAxisMarkers(_ context: GraphicsContext) {
    context.fill(Path(CGRect(x: 1, y: 1, width: 4, height: 4)), with: .color(Color(red: 1, green: 0, blue: 0)))
    context.fill(Path(CGRect(x: 9, y: 1, width: 4, height: 4)), with: .color(Color(red: 0, green: 0, blue: 1)))
}

private struct PaddingGeometryRenderer: TextRenderer {
    let displayPadding: EdgeInsets
    let recorder: PaddingDrawRecorder

    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        text.sizeThatFits(proposal)
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard !layout.isEmpty else { return }
        for line in layout { context.draw(line) }
        // Marks the real GraphicsContext origin, independent of glyph shaping.
        paddingAxisMarkers(context)
        recorder.record()
    }
}

private struct PaddingImage: Equatable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init(_ image: UIImage) {
        let cg = image.cgImage!
        width = cg.width; height = cg.height
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            let copy = CGContext(data: raw.baseAddress, width: cg.width, height: cg.height,
                                 bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: flags)!
            copy.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        rgba = bytes
    }

    func markerCenter(_ channel: Int) -> CGPoint {
        let other1 = (channel + 1) % 3, other2 = (channel + 2) % 3
        var count = 0, x = 0, y = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let dominant = Int(rgba[i + channel])
            if dominant > 120 && dominant > Int(rgba[i + other1]) + 60 && dominant > Int(rgba[i + other2]) + 60 {
                count += 1; x += (i / 4) % width; y += (i / 4) / width
            }
        }
        precondition(count >= 8, "Missing colored Canvas marker")
        return CGPoint(x: CGFloat(x) / CGFloat(count), y: CGFloat(y) / CGFloat(count))
    }

    var blackInk: Int {
        stride(from: 0, to: rgba.count, by: 4).filter {
            rgba[$0] < 100 && rgba[$0 + 1] < 100 && rgba[$0 + 2] < 100
        }.count
    }

    func difference(_ other: PaddingImage) -> Int {
        precondition(width == other.width && height == other.height)
        return stride(from: 0, to: rgba.count, by: 4).filter { i in
            (0..<3).contains { abs(Int(rgba[i + $0]) - Int(other.rgba[i + $0])) > 18 }
        }.count
    }
}

@MainActor
func verifyTextDisplayPaddingGeometry() {
    let asymmetric = EdgeInsets(top: 6, leading: 18, bottom: 4, trailing: 2)
    let reversed = EdgeInsets(top: 6, leading: 2, bottom: 4, trailing: 18)
    let zeros = EdgeInsets()
    func capture<V: View>(_ view: V, direction: LayoutDirection, ready: () -> Bool = { true }) -> PaddingImage {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 180, height: 100))
        let content = view.frame(width: 180, height: 100).background(Color(white: 1))
            .environment(\.layoutDirection, direction).environment(\.colorScheme, .light)
        let host = UIHostingController(rootView: content)
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.backgroundColor = .white
        defer { host.view.removeFromSuperview() }
        var previous: PaddingImage?
        let deadline = Date().addingTimeInterval(2)
        repeat {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.035))
            host.view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1; format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds, format: format).image {
                host.view.layer.render(in: $0.cgContext)
            }
            let pixels = PaddingImage(image)
            if let previous, pixels == previous, ready() { return pixels }
            previous = pixels
        } while Date() < deadline
        preconditionFailure("Text display padding fixture did not settle")
    }

    // Calibrate the real platform's Canvas x axis and directional negative
    // padding independently of TextRenderer. This is not a host stand-in.
    func canvas(_ padding: EdgeInsets, _ direction: LayoutDirection) -> PaddingImage {
        capture(Color(white: 0, opacity: 0).frame(width: 44, height: 26).overlay {
            Canvas { context, _ in paddingAxisMarkers(context) }
                .padding(EdgeInsets(top: -padding.top, leading: -padding.leading,
                                    bottom: -padding.bottom, trailing: -padding.trailing))
        }, direction: direction)
    }
    func text(_ padding: EdgeInsets, _ direction: LayoutDirection) -> PaddingImage {
        let recorder = PaddingDrawRecorder()
        let rendered = Text(verbatim: "ABCD").font(.system(size: 24, design: .monospaced))
            .foregroundColor(Color(white: 0))
            .modifier(_TextRendererViewModifier(renderer: PaddingGeometryRenderer(displayPadding: padding, recorder: recorder)))
        return capture(rendered, direction: direction) { recorder.count > 0 }
    }
    func close(_ a: CGFloat, _ b: CGFloat, _ label: String) {
        precondition(abs(a - b) <= 1, "\(label): got \(a), expected \(b)")
    }
    for (direction, physicalLeft) in [(LayoutDirection.leftToRight, CGFloat(18)), (.rightToLeft, 2)] {
        let plainCanvas = canvas(zeros, direction)
        let extendedCanvas = canvas(asymmetric, direction)
        let canvasOrigin = plainCanvas.markerCenter(0)
        precondition(plainCanvas.markerCenter(2).x > canvasOrigin.x,
                     "Canvas user-space x must increase toward physical right")
        close(extendedCanvas.markerCenter(0).x - canvasOrigin.x, -physicalLeft,
              "Native directional padding's physical left expansion")
        close(abs(extendedCanvas.markerCenter(0).y - canvasOrigin.y), 6,
              "Native directional padding's top expansion")

        let baseline = text(zeros, direction)
        precondition(baseline.blackInk > 25, "Renderer must draw actual glyphs")
        let anchor = baseline.markerCenter(0)
        precondition(baseline.markerCenter(2).x > anchor.x)
        for padding in [asymmetric, reversed] {
            let padded = text(padding, direction)
            for color in [0, 2] {
                let a = baseline.markerCenter(color), b = padded.markerCenter(color)
                close(b.x, a.x, "TextRenderer padded drawing x origin")
                close(b.y, a.y, "TextRenderer padded drawing y origin")
            }
            precondition(abs(padded.blackInk - baseline.blackInk) <= max(4, baseline.blackInk / 10))
            precondition(padded.difference(baseline) <= max(4, baseline.blackInk / 10),
                         "Display padding must not move existing glyphs")
        }
    }
    print("SWIFTUI_TEXT_DISPLAY_PADDING_DIRECT_PASS canvas=physical RTL=origin-stable LTR=origin-stable glyphs=stable")
}
