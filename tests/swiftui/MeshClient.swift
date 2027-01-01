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
    }
}
