import Foundation

// Host-only stand-ins for the SwiftUI input and CoreGraphics output of the
// actual MeshRasterizer.swift. The test runner keeps all production mesh math,
// budget enforcement, and sample interpolation; these merely supply resolved
// device-space RGBA values and return the resulting raw pixels.
struct EnvironmentValues {}

struct CGImage {
    let width: Int
    let height: Int
    let pixels: [UInt8]
    let remainingSamples: Int

    func pixel(_ x: Int, _ y: Int) -> [Int] {
        let start = (y * width + x) * 4
        return pixels[start..<(start + 4)].map(Int.init)
    }
}

struct Color {
    struct Resolved {
        let red: Float
        let green: Float
        let blue: Float
        let opacity: Float

        init(red: Float, green: Float, blue: Float, opacity: Float = 1) {
            self.red = red
            self.green = green
            self.blue = blue
            self.opacity = opacity
        }

        // Perceptual conversion belongs to production Color.Resolved, not
        // this fixture. Fail if a device-space test accidentally exercises it.
        var oklab: SIMD3<Float> { fatalError("Host test uses device-space colors") }
        init(oklab: SIMD3<Float>, opacity: Float) { fatalError("Host test uses device-space colors") }
    }
}

struct MeshGradient {
    struct BezierPoint {
        var position: SIMD2<Float>
        var leadingControlPoint: SIMD2<Float>
        var topControlPoint: SIMD2<Float>
        var trailingControlPoint: SIMD2<Float>
        var bottomControlPoint: SIMD2<Float>
    }

    enum Locations {
        case points([SIMD2<Float>])
        case bezierPoints([BezierPoint])
    }

    enum ColorSpace { case device, perceptual }

    let width: Int
    let height: Int
    let locations: Locations
    let colors: [Color.Resolved]
    var smoothsColors = false
    var colorSpace = ColorSpace.device

    // The test supplies valid, already-resolved colors. Real SwiftUI color
    // resolution and invalid-input classification are covered separately.
    func resolved(in environment: EnvironmentValues) -> [Color.Resolved]? { colors }
}

@main
struct MeshRasterizerHostTests {
    private static let red = Color.Resolved(red: 1, green: 0, blue: 0)
    private static let green = Color.Resolved(red: 0, green: 1, blue: 0)
    private static let blue = Color.Resolved(red: 0, green: 0, blue: 1)
    private static let white = Color.Resolved(red: 1, green: 1, blue: 1)
    private static let black = Color.Resolved(red: 0, green: 0, blue: 0)

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else {
            print("MESH_SAMPLE_BUDGET_FAIL: \(message)")
            exit(1)
        }
    }

    private static func regular(_ width: Int, _ height: Int) -> [SIMD2<Float>] {
        (0..<(width * height)).map {
            SIMD2(Float($0 % width) / Float(width - 1), Float($0 / width) / Float(height - 1))
        }
    }

    private static func skewedStrips(_ count: Int, transpose: Bool) -> [SIMD2<Float>] {
        // For each x, y=(1-x)*t²+x*(2t-t²) is strictly increasing with
        // row t. These narrow slanted cells tile the square without folds.
        let strips = (0..<count).map { row -> (SIMD2<Float>, SIMD2<Float>) in
            let t = Float(row) / Float(count - 1)
            return (SIMD2(0, t*t), SIMD2(1, 2*t-t*t))
        }
        if transpose {
            return strips.map { SIMD2($0.0.y, $0.0.x) } + strips.map { SIMD2($0.1.y, $0.1.x) }
        }
        return strips.flatMap { [$0.0, $0.1] }
    }

    private static func rendered(_ mesh: MeshGradient, _ label: String) -> CGImage {
        guard let image = mesh.image(in: EnvironmentValues()) else {
            print("MESH_SAMPLE_BUDGET_FAIL: \(label) unexpectedly fell back")
            exit(1)
        }
        require(image.width == 128 && image.height == 128 && image.pixels.count == 128 * 128 * 4,
                "\(label) dimensions")
        require(image.remainingSamples >= 0, "\(label) exhausted budget")
        return image
    }

    private static func check(_ actual: [Int], _ expected: [Int], tolerance: Int = 3) {
        require(actual.count == expected.count && zip(actual, expected).allSatisfy {
            abs($0 - $1) <= tolerance
        }, "RGBA \(actual), expected \(expected)")
    }

    static func main() {
        // Both extreme aspect ratios are valid 4096-vertex grids, not folds.
        // Every one of the 16,384 sample centers must yield opaque red.
        for (columns, rows) in [(2, 2048), (2048, 2)] {
            let points = regular(columns, rows)
            let mesh = MeshGradient(width: columns, height: rows, locations: .points(points),
                                    colors: Array(repeating: red, count: points.count))
            let image = rendered(mesh, "\(columns)x\(rows) regular grid")
            require(stride(from: 0, to: image.pixels.count, by: 4).allSatisfy {
                image.pixels[$0] == 255 && image.pixels[$0+1] == 0 &&
                    image.pixels[$0+2] == 0 && image.pixels[$0+3] == 255
            }, "\(columns)x\(rows) dense grid coverage")
        }

        // Even a 128-vertex, nonoverlapping skewed grid previously exhausted
        // the sample budget. Cover both orientations, including the maximum
        // allowed 4096 vertices; uniform opaque red has an exact pixel oracle.
        for count in [64, 2048] {
            for transpose in [false, true] {
                let points = skewedStrips(count, transpose: transpose)
                let mesh = MeshGradient(width: transpose ? count : 2, height: transpose ? 2 : count,
                                        locations: .points(points), colors: Array(repeating: red, count: points.count))
                let image = rendered(mesh, "\(count) skewed strips transposed=\(transpose)")
                require(stride(from: 0, to: image.pixels.count, by: 4).allSatisfy {
                    image.pixels[$0] == 255 && image.pixels[$0+1] == 0 &&
                        image.pixels[$0+2] == 0 && image.pixels[$0+3] == 255
                }, "\(count) skewed strips transposed=\(transpose) coverage")
            }
        }

        // Along an unsmoothed two-column mesh, x is the affine color
        // coordinate no matter how the intermediate horizontal rows bend.
        let skewed = MeshGradient(width: 2, height: 8, locations: .points(skewedStrips(8, transpose: false)),
                                  colors: (0..<8).flatMap { _ in [red, green] })
        let skewedImage = rendered(skewed, "skewed linear color oracle")
        for y in 0..<128 {
            for x in 0..<128 {
                let u = (Double(x) + 0.5) / 128
                check(skewedImage.pixel(x, y), [Int(((1-u)*255).rounded()), Int((u*255).rounded()), 0, 255], tolerance: 1)
            }
        }

        // Finite but subpixel geometry, collapsed cells, and wholly
        // offscreen cells must not trap or write a phantom sample.
        for (label, points) in [
            ("subpixel sliver", [[0.51,0], [0.5100001,0], [0.51,1], [0.5100001,1]] as [SIMD2<Float>]),
            ("collapsed", [[0.51,0], [0.51,0], [0.51,1], [0.51,1]]),
            ("offscreen", [[-0.2,0], [-0.1,0], [-0.2,1], [-0.1,1]]),
        ] {
            let mesh = MeshGradient(width: 2, height: 2, locations: .points(points), colors: Array(repeating: red, count: 4))
            require(rendered(mesh, label).pixels.allSatisfy { $0 == 0 }, "\(label) painted a sample")
        }

        let points = regular(2, 2)
        let field = MeshGradient(width: 2, height: 2, locations: .points(points),
                                 colors: [red, green, blue, white])
        let basic = rendered(field, "ordinary gradient")
        check(basic.pixel(0, 0), [255, 0, 0, 255])
        check(basic.pixel(127, 0), [0, 255, 0, 255])
        check(basic.pixel(0, 127), [0, 0, 255, 255])
        check(basic.pixel(127, 127), [255, 255, 255, 255])
        check(basic.pixel(64, 64), [128, 128, 128, 255])

        var ramp = MeshGradient(width: 2, height: 2, locations: .points(points),
                                colors: [black, white, black, white])
        let linear = rendered(ramp, "linear ramp").pixel(32, 64)
        ramp.smoothsColors = true
        let smooth = rendered(ramp, "smooth ramp").pixel(32, 64)
        check(linear, [65, 65, 65, 255])
        check(smooth, [41, 41, 41, 255])

        let cropped = MeshGradient(width: 2, height: 2,
                                   locations: .points([[0.5,0], [1,0], [0.5,1], [1,1]]),
                                   colors: Array(repeating: red, count: 4))
        let crop = rendered(cropped, "cropped grid")
        check(crop.pixel(20, 64), [0, 0, 0, 0], tolerance: 0)
        check(crop.pixel(100, 64), [255, 0, 0, 255], tolerance: 0)

        // Every finite rectangle below reaches an ordinary, in-view right
        // or bottom edge. Clipping a rectangle cannot erase its visible
        // area merely because the opposite edge is very far offscreen.
        var offscreenFailures = 0
        var offscreenCases = 0
        func checkRectangle(minimum: Float, maximum: Float, transpose: Bool,
                            visible: (Float) -> Bool) {
            var positions: [SIMD2<Float>] = [[minimum,0], [maximum,0], [minimum,1], [maximum,1]]
            if transpose { positions = positions.map { SIMD2($0.y, $0.x) } }
            // Explicit endpoint-coincident controls define monotonic
            // cubics along the same four straight rectangle edges.
            let controls = positions.map {
                MeshGradient.BezierPoint(position: $0, leadingControlPoint: $0, topControlPoint: $0,
                                         trailingControlPoint: $0, bottomControlPoint: $0)
            }
            for (name, locations) in [("points", MeshGradient.Locations.points(positions)),
                                      ("bezier", .bezierPoints(controls))] {
                offscreenCases += 1
                let mesh = MeshGradient(width: 2, height: 2, locations: locations,
                                        colors: Array(repeating: red, count: 4))
                let image = rendered(mesh, "oversized rectangle")
                var incorrect = 0
                for y in 0..<128 {
                    for x in 0..<128 {
                        let center = (Float(transpose ? y : x) + 0.5) / 128
                        if image.pixel(x, y) != (visible(center) ? [255,0,0,255] : [0,0,0,0]) {
                            incorrect += 1
                        }
                    }
                }
                if incorrect > 0 {
                    offscreenFailures += 1
                    print("oversized mismatch \(name) [\(minimum),\(maximum)] transpose=\(transpose) count=\(incorrect)")
                }
            }
        }
        let extrema = Float.greatestFiniteMagnitude
        for transpose in [false, true] {
            for far in [Float(2), Float(1e8), extrema] {
                for edge: Float in [0.5, 1] {
                    checkRectangle(minimum: -far, maximum: edge, transpose: transpose) { $0 <= edge }
                    checkRectangle(minimum: 1 - edge, maximum: far, transpose: transpose) { $0 >= 1 - edge }
                }
            }
            // Opposite finite extrema give a finite convex interpolated
            // coordinate even though their Float difference is infinite.
            checkRectangle(minimum: -extrema, maximum: extrema, transpose: transpose) { _ in true }
        }
        require(offscreenFailures == 0, "oversized finite geometry failures=\(offscreenFailures)")

        var curved = points.map { point in
            MeshGradient.BezierPoint(position: point, leadingControlPoint: point - [1.0/3,0],
                                     topControlPoint: point - [0,1.0/3], trailingControlPoint: point + [1.0/3,0],
                                     bottomControlPoint: point + [0,1.0/3])
        }
        curved[0].trailingControlPoint.y = 0.6
        curved[1].leadingControlPoint.y = 0.6
        let halfRed = Color.Resolved(red: 1, green: 0, blue: 0, opacity: 0.5)
        let bent = MeshGradient(width: 2, height: 2, locations: .bezierPoints(curved),
                                colors: Array(repeating: halfRed, count: 4))
        let curve = rendered(bent, "curved grid")
        check(curve.pixel(64, 20), [0, 0, 0, 0])
        check(curve.pixel(64, 100), [128, 0, 0, 128])

        var perturbed = regular(3, 3)
        perturbed[4] = SIMD2(0.43, 0.57)
        let seam = MeshGradient(width: 3, height: 3, locations: .points(perturbed),
                                colors: [red,green,blue, white,blue,red, green,white,red])
        let seamImage = rendered(seam, "shared grid seams")
        require(stride(from: 3, to: seamImage.pixels.count, by: 4).allSatisfy {
            seamImage.pixels[$0] == 255
        }, "shared seam left an uncovered pixel")

        // Preserve the work cap for genuinely overlapping geometry.
        let folded = (0..<4096).map { SIMD2(Float($0 % 2), Float(($0 / 64) % 2)) }
        let overlap = MeshGradient(width: 64, height: 64, locations: .points(folded),
                                   colors: Array(repeating: red, count: 4096))
        require(overlap.image(in: EnvironmentValues()) == nil, "folded grid bypassed the sample budget")

        // Repeated thin diagonal bands contain no pixel centers (their
        // y-x offsets lie strictly between 0 and 1/128), yet every triangle
        // has a tall bounding box. The separate row budget must stop these
        // folds even though they never exhaust the painted-sample budget.
        let narrowFolds: [SIMD2<Float>] = (0..<4096).map { index in
            let x: Float = index % 2 == 0 ? 0 : 0.998
            let offset: Float = (index / 64) % 2 == 0 ? 0.001 : 0.0011
            return SIMD2(x, x + offset)
        }
        let emptyFold = MeshGradient(width: 64, height: 64, locations: .points(narrowFolds),
                                     colors: Array(repeating: red, count: narrowFolds.count))
        require(emptyFold.image(in: EnvironmentValues()) == nil, "empty diagonal folds bypassed the row budget")
        print("MESH_SAMPLE_BUDGET_HOST_PASS dense=2x2048,2048x2 full=2x16384 corners=4 smooth=1 cropped=1 curved=1 seams=covered folded=bounded skewed=4x16384 skewed_ramp=16384 empty=3 row_budget=bounded oversized=\(offscreenCases)x16384")
    }
}
