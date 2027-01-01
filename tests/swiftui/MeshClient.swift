import SwiftUI
import UIKit

@MainActor
private func pixels<V: View>(_ view: V) -> (Int, Int) -> [Int] {
    let image = ImageRenderer(content: view.frame(width: 64, height: 64)).cgImage!
    precondition(image.width == 64 && image.height == 64)
    let bitmap = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 256,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    bitmap.draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
    return { x, y in
        // ImageRenderer on iOS 16 draws the top of the SwiftUI view into
        // the last row of this untransformed Core Graphics context.
        let p = bitmap.data!.assumingMemoryBound(to: UInt8.self).advanced(by: (63 - y) * 256 + x * 4)
        return (0...3).map { Int(p[$0]) }
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifyMesh() {
        let grid: [SIMD2<Float>] = [[0, 0], [1, 0], [0, 1], [1, 1]]
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let field = MeshGradient(width: 2, height: 2, points: grid, colors: [red, green, blue, .white],
                                 smoothsColors: false)
        let first = pixels(field)
        func check(_ actual: [Int], _ expected: [Int], tolerance: Int = 10, line: UInt = #line) {
            precondition(zip(actual, expected).allSatisfy { abs($0 - $1) <= tolerance },
                         "RGBA \(actual), expected \(expected)", line: line)
        }
        let reference = pixels(VStack(spacing: 0) { red; blue })
        check(reference(0, 0), [255, 0, 0, 255])
        check(reference(0, 63), [0, 0, 255, 255])
        check(first(0, 0), [255, 0, 0, 255])
        check(first(63, 0), [0, 255, 0, 255])
        check(first(0, 63), [0, 0, 255, 255])
        check(first(63, 63), [255, 255, 255, 255])
        check(first(32, 32), [128, 128, 128, 255])
        var copy = field
        copy.locations = .points([[0.5, 0], [1, 0], [0.5, 1], [1, 1]])
        copy.background = .black
        precondition(copy != field && field.width == 2 && field.height == 2)
        let cropped = pixels(copy)
        check(cropped(12, 4), [0, 0, 0, 255])
        check(cropped(40, 0), [187, 68, 2, 255])
        copy.width = Int.max
        check(pixels(copy)(50, 50), [0, 0, 0, 255])
        let straight = grid.map { p in
            MeshGradient.BezierPoint(position: p, leadingControlPoint: p - [1.0 / 3, 0],
                                     topControlPoint: p - [0, 1.0 / 3],
                                     trailingControlPoint: p + [1.0 / 3, 0],
                                     bottomControlPoint: p + [0, 1.0 / 3])
        }
        var bent = straight
        bent[0].trailingControlPoint.y = 0.6
        bent[1].leadingControlPoint.y = 0.6
        let encoded = Array(repeating: Color.Resolved(red: 1, green: 0, blue: 0, opacity: 0.5), count: 4)
        let patch = MeshGradient(width: 2, height: 2, bezierPoints: bent, resolvedColors: encoded, background: blue)
        let bentPixels = pixels(patch)
        check(bentPixels(32, 10), [0, 0, 255, 255])
        check(bentPixels(32, 50), [128, 0, 128, 255])

        var ramp = MeshGradient(width: 2, height: 2, points: grid, colors: [.black, .white, .black, .white],
                                smoothsColors: false, colorSpace: .device)
        check(pixels(ramp)(16, 32), [66, 66, 66, 255], tolerance: 4)
        ramp.smoothsColors = true
        check(pixels(ramp)(16, 32), [42, 42, 42, 255], tolerance: 4)
        ramp.smoothsColors = false
        ramp.colorSpace = .perceptual
        check(pixels(ramp)(32, 32), [101, 101, 101, 255], tolerance: 5)
        ramp.background = green
        var badColors = encoded
        badColors[0].linearRed = .nan
        ramp.colors = .resolvedColors(badColors)
        check(pixels(ramp)(32, 32), [0, 255, 0, 255])
        ramp.colors = .resolvedColors(encoded)
        ramp.locations = .points([[0, .infinity], [1, 0], [0, 1], [1, 1]])
        check(pixels(ramp)(32, 32), [0, 255, 0, 255])
        // The legal maximum vertex count can have subpixel rows or columns.
        // A regular grid covers the entire image and must not consume the
        // folded-grid budget on triangles with no possible sample center.
        let denseRed = Color.Resolved(red: 1, green: 0, blue: 0, opacity: 1)
        for (columns, rows) in [(2, 2048), (2048, 2)] {
            let points = (0..<(columns * rows)).map {
                SIMD2<Float>(Float($0 % columns) / Float(columns - 1),
                             Float($0 / columns) / Float(rows - 1))
            }
            let dense = MeshGradient(width: columns, height: rows, locations: .points(points),
                                     colors: .resolvedColors(Array(repeating: denseRed, count: points.count)),
                                     background: green, smoothsColors: false)
            let sample = pixels(dense)
            for y in 0..<64 {
                for x in 0..<64 { check(sample(x, y), [255, 0, 0, 255], tolerance: 4) }
            }
        }
        let folded = (0..<4096).map { SIMD2<Float>(Float($0 % 2), Float(($0 / 64) % 2)) }
        let overlap = MeshGradient(width: 64, height: 64, points: folded,
                                   resolvedColors: Array(repeating: encoded[0], count: 4096), background: green)
        check(pixels(overlap)(32, 32), [0, 255, 0, 255])

        let horizontal = MeshGradient(width: 2, height: 2, points: grid, colors: [red, blue, red, blue])
        let fill = pixels(Rectangle().fill(horizontal))
        check(fill(0, 25), [255, 0, 0, 255])
        check(fill(63, 25), [0, 0, 255, 255])
        let dynamic = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
        let theme = MeshGradient(width: 2, height: 2, points: grid, colors: Array(repeating: dynamic, count: 4))
        check(pixels(theme.environment(\.colorScheme, .dark))(32, 32), [255, 255, 255, 255])
        check(pixels(theme.environment(\.colorScheme, .light))(32, 32), [0, 0, 0, 255])
        print("SWIFTUI_MESH_PASS corners=4 center=128 bezier=curved alpha=0.5 malformed=background axes=horizontal themes=2 interpolation=2 smooth=1 folded=bounded")
        verifyMeshProjection()
    }

    @MainActor
    static func verifyMeshProjection() {
        // The iOS 16 ShapeStyle fallback projects onto one axis. Test through
        // real public Rectangle.fill, not the separate 2D MeshGradient View.
        let grid: [SIMD2<Float>] = (0..<9).map {
            SIMD2(Float($0 % 3) / 2, Float($0 / 3) / 2)
        }
        let visible = [Color.Resolved(red: 1, green: 0, blue: 0),
                       Color.Resolved(red: 0, green: 1, blue: 0),
                       Color.Resolved(red: 0, green: 0, blue: 1)]
        let hiddenHues = [Color.Resolved(red: 1, green: 0, blue: 0, opacity: 0),
                          Color.Resolved(red: 0, green: 1, blue: 0, opacity: 0),
                          Color.Resolved(red: 0, green: 0, blue: 1, opacity: 0)]
        let hiddenBlack = Array(repeating: Color.Resolved(red: 0, green: 0, blue: 0, opacity: 0), count: 3)
        func transpose(_ colors: [Color.Resolved]) -> [Color.Resolved] {
            (0..<9).map { colors[($0 % 3) * 3 + $0 / 3] }
        }
        func projection(_ values: [Color.Resolved]) -> (Int, Int) -> [Int] {
            let mesh = MeshGradient(width: 3, height: 3, locations: .points(grid),
                                    colors: .resolvedColors(values),
                                    smoothsColors: false, colorSpace: .device)
            return pixels(Rectangle().fill(mesh).background(Color.black)
                          .environment(\.layoutDirection, .leftToRight))
        }
        // Render an explicit native LinearGradient reference using the known
        // premultiplied averages, rather than assuming an absolute RGB byte
        // value across device color management and compositing.
        func reference(_ colors: [Color], horizontal: Bool) -> (Int, Int) -> [Int] {
            let stops = colors.enumerated().map {
                Gradient.Stop(color: $0.element, location: CGFloat($0.offset) / 2)
            }
            let gradient = LinearGradient(gradient: Gradient(stops: stops),
                                          startPoint: horizontal ? .leading : .top,
                                          endPoint: horizontal ? .trailing : .bottom)
            return pixels(Rectangle().fill(gradient).background(Color.black)
                          .environment(\.layoutDirection, .leftToRight))
        }
        func compare(_ actual: (Int, Int) -> [Int], _ expected: (Int, Int) -> [Int],
                     tolerance: Int, label: String) {
            for y in 0..<64 {
                for x in 0..<64 {
                    let a = actual(x, y), b = expected(x, y)
                    precondition(zip(a, b).allSatisfy { abs($0 - $1) <= tolerance },
                                 "\(label) at \(x),\(y): RGBA \(a), expected \(b)")
                }
            }
        }
        let alpha = 2.0 / 3
        let expected = [Color(.sRGB, red: 1, green: 0, blue: 0, opacity: alpha),
                        Color(.sRGB, red: 0, green: 1, blue: 0, opacity: alpha),
                        Color(.sRGB, red: 0, green: 0, blue: 1, opacity: alpha)]
        let hues = visible + visible + hiddenHues
        let black = visible + visible + hiddenBlack
        let horizontal = projection(hues)
        compare(horizontal, projection(black), tolerance: 1, label: "hidden horizontal RGB")
        compare(horizontal, reference(expected, horizontal: true), tolerance: 3,
                label: "horizontal hue and alpha")
        let left = horizontal(0, 32), middle = horizontal(32, 32)
        precondition(left[0] > 100 && left[1] < 20 && left[2] < 20 && left[3] == 255)
        precondition(middle[1] > 100 && middle[0] < 20 && middle[2] < 20 && middle[3] == 255)

        let vertical = projection(transpose(hues))
        compare(vertical, projection(transpose(black)), tolerance: 1, label: "hidden vertical RGB")
        compare(vertical, reference(expected, horizontal: false), tolerance: 3,
                label: "vertical hue and alpha")
        let top = vertical(32, 0), center = vertical(32, 32)
        precondition(top[0] > 100 && top[1] < 20 && top[2] < 20 && top[3] == 255)
        precondition(center[1] > 100 && center[0] < 20 && center[2] < 20 && center[3] == 255)

        // Two opaque primary rows and one half-alpha secondary row:
        // averaged alpha = 5/6, unpremultiplied secondary channel = 1/5.
        let secondary = [Color.Resolved(red: 1, green: 1, blue: 0, opacity: 0.5),
                         Color.Resolved(red: 0, green: 1, blue: 1, opacity: 0.5),
                         Color.Resolved(red: 1, green: 0, blue: 1, opacity: 0.5)]
        let weightedAlpha = 5.0 / 6
        let weighted = [Color(.sRGB, red: 1, green: 0.2, blue: 0, opacity: weightedAlpha),
                        Color(.sRGB, red: 0, green: 1, blue: 0.2, opacity: weightedAlpha),
                        Color(.sRGB, red: 0.2, green: 0, blue: 1, opacity: weightedAlpha)]
        compare(projection(visible + visible + secondary), reference(weighted, horizontal: true),
                tolerance: 3, label: "weighted visible color and alpha")
        compare(projection(hiddenHues + hiddenHues + hiddenHues), pixels(Color.black),
                tolerance: 1, label: "zero alpha")
        print("SWIFTUI_MESH_PROJECTION_PASS invisibleRGB=invariant horizontal=reference vertical=reference alpha=weighted zero=clear")
    }
}
