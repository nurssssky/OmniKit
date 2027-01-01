import CoreGraphics
import Foundation
import SwiftUI

private typealias Point = SIMD2<Float>
private typealias RGBA = SIMD4<Float>

private func mix(_ a: Point, _ b: Point, _ t: Float) -> Point { a + (b - a) * t }

private func curve(_ a: Point, _ b: Point, _ c: Point, _ d: Point, _ t: Float) -> Point {
    let middle = mix(b, c, t)
    let left = mix(mix(a, b, t), middle, t)
    let right = mix(middle, mix(c, d, t), t)
    return mix(left, right, t)
}

private struct Vertex {
    let point: Point
    let color: RGBA
}

// A small premultiplied RGBA texture keeps memory use independent of the
// size of the SwiftUI host. A grid cell is tessellated in parameter space,
// then clipped to the unit square during triangle rasterization.
private struct MeshRasterizer {
    static let side = 128
    var pixels = [UInt8](repeating: 0, count: side * side * 4)
    // Folded grids can cover the entire image thousands of times. Limit
    // sample visits and also bound the work of scanning rows that contain
    // few or no samples. Discard a partial render if either budget runs out.
    var remainingSamples = side * side * 32
    private var remainingRows = side * side * 32
    var exhausted: Bool { remainingSamples < 0 || remainingRows < 0 }

    private func cross(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { a.x * b.y - a.y * b.x }

    mutating func draw(_ a: Vertex, _ b: Vertex, _ c: Vertex) {
        func finite(_ p: Point) -> Bool { p.x.isFinite && p.y.isFinite }
        guard !exhausted, finite(a.point), finite(b.point), finite(c.point) else { return }
        // Use the same affine barycentric calculation for scanline clipping
        // and for inner sample acceptance. Double avoids avoidable Float
        // overflow/cancellation for narrow or partly offscreen triangles.
        let origin = SIMD2(Double(a.point.x), Double(a.point.y))
        let ab = SIMD2(Double(b.point.x), Double(b.point.y)) - origin
        let ac = SIMD2(Double(c.point.x), Double(c.point.y)) - origin
        let determinant = cross(ab, ac)
        guard determinant.isFinite && abs(determinant) > 1e-10 else { return }
        let scale = Double(Self.side)
        let tolerance = 0.00001
        func range(_ x: Float, _ y: Float, _ z: Float) -> Range<Int> {
            let minimum = Double(min(x, y, z))
            let maximum = Double(max(x, y, z))
            let start = min(1, max(0, minimum)) * scale
            let end = min(1, max(0, maximum)) * scale
            // Bound to the clipped box, retaining the existing subpixel
            // rejection with tolerance for two slightly negative weights.
            let margin = (maximum - minimum) * 0.000021 + Double(Float.ulpOfOne) * 8
            let firstCenter = (min(1, max(0, minimum - margin)) * scale - 0.5).rounded(.up)
            let lastCenter = (min(1, max(0, maximum + margin)) * scale - 0.5).rounded(.down)
            guard firstCenter <= lastCenter else { return 0..<0 }
            return Int(start)..<Int(end.rounded(.up))
        }
        let columns = range(a.point.x, b.point.x, c.point.x)
        let rows = range(a.point.y, b.point.y, c.point.y)
        guard !columns.isEmpty, !rows.isEmpty else { return }
        remainingRows -= rows.count
        guard !exhausted else { return }
        let colorAB = b.color - a.color
        let colorAC = c.color - a.color
        let uStep = ac.y / (determinant * scale)
        let vStep = -ab.y / (determinant * scale)
        let firstX = 0.5 / scale - origin.x
        for y in rows {
            let distance = SIMD2(firstX, (Double(y) + 0.5) / scale - origin.y)
            let uStart = cross(distance, ac) / determinant
            let vStart = cross(ab, distance) / determinant
            // u(x), v(x), and 1-u(x)-v(x) are affine in the sample column.
            // The intersection of their three tolerant half-planes is an
            // interval. A bounding rectangle grossly overcharges skewed,
            // nonoverlapping thin cells; charge only this conservative span.
            var lower = Double(columns.lowerBound)
            var upper = Double(columns.upperBound - 1)
            // Expand by a roundoff bound for the affine evaluations and the
            // subtraction forming the third weight. The inner acceptance
            // test remains authoritative; this cannot add colored samples.
            let slack = 16 * Double.ulpOfOne * (1 + abs(uStart) + abs(vStart)
                + (abs(uStep) + abs(vStep)) * scale)
            let threshold = -tolerance - slack
            func restrict(_ step: Double, _ start: Double) -> Bool {
                if step == 0 { return start >= threshold }
                let edge = (threshold - start) / step
                if step > 0 { lower = max(lower, edge) }
                else { upper = min(upper, edge) }
                return lower <= upper
            }
            guard restrict(uStep, uStart), restrict(vStep, vStart),
                  restrict(-uStep - vStep, 1 - uStart - vStart),
                  lower.isFinite, upper.isFinite else { continue }
            // Bounds are clipped to integer-convertible image indices.
            let roundingSlack = 32 * Double.ulpOfOne * scale
            let first = max(columns.lowerBound, Int((lower - roundingSlack).rounded(.up)))
            let last = min(columns.upperBound - 1, Int((upper + roundingSlack).rounded(.down)))
            guard first <= last else { continue }
            remainingSamples -= last - first + 1
            guard !exhausted else { return }
            for x in first...last {
                let u = uStart + uStep * Double(x)
                let v = vStart + vStep * Double(x)
                guard u >= -tolerance, v >= -tolerance, u + v <= 1 + tolerance else { continue }
                let rgba = a.color + colorAB * Float(u) + colorAC * Float(v)
                let index = (y * Self.side + x) * 4
                let alpha = max(0, min(1, rgba.w))
                for channel in 0..<3 {
                    let value = rgba[channel].isFinite ? max(0, min(alpha, rgba[channel])) : 0
                    pixels[index + channel] = UInt8((value * 255).rounded())
                }
                pixels[index + 3] = UInt8((alpha * 255).rounded())
            }
        }
    }

    func image() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: Self.side, height: Self.side, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: Self.side * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

extension MeshGradient {
    func image(in environment: EnvironmentValues) -> CGImage? {
        guard let values = resolved(in: environment) else { return nil }
        let perceptual = colorSpace == .perceptual
        let colors = values.map { value -> RGBA in
            let alpha = max(0, min(1, value.opacity))
            let components = perceptual ? value.oklab : SIMD3(value.red, value.green, value.blue)
            return RGBA(components, 1) * alpha
        }
        let steps = max(1, min(12, 72 / max(width, height)))
        var rasterizer = MeshRasterizer()
        for row in 0..<(height - 1) {
            for column in 0..<(width - 1) {
                let a = row * width + column
                let b = a + 1
                let c = a + width
                let d = c + 1

                func position(_ u: Float, _ v: Float) -> Point {
                    switch locations {
                    case let .points(p):
                        return mix(mix(p[a], p[b], u), mix(p[c], p[d], u), v)
                    case let .bezierPoints(p):
                        // Coons patch: blend the four cubic boundaries, then
                        // remove their duplicate bilinear corner contribution.
                        let top = curve(p[a].position, p[a].trailingControlPoint, p[b].leadingControlPoint, p[b].position, u)
                        let bottom = curve(p[c].position, p[c].trailingControlPoint, p[d].leadingControlPoint, p[d].position, u)
                        let left = curve(p[a].position, p[a].bottomControlPoint, p[c].topControlPoint, p[c].position, v)
                        let right = curve(p[b].position, p[b].bottomControlPoint, p[d].topControlPoint, p[d].position, v)
                        let corners = mix(mix(p[a].position, p[b].position, u), mix(p[c].position, p[d].position, u), v)
                        return mix(top, bottom, v) + mix(left, right, u) - corners
                    }
                }

                func vertex(_ x: Int, _ y: Int) -> Vertex {
                    let u = Float(x) / Float(steps)
                    let v = Float(y) / Float(steps)
                    let s = smoothsColors ? u * u * (3 - 2 * u) : u
                    let t = smoothsColors ? v * v * (3 - 2 * v) : v
                    let top = colors[a] + (colors[b] - colors[a]) * s
                    let bottom = colors[c] + (colors[d] - colors[c]) * s
                    var color = top + (bottom - top) * t
                    if perceptual, color.w > 0 {
                        let lab = SIMD3(color.x, color.y, color.z) / color.w
                        let rgb = Color.Resolved(oklab: lab, opacity: color.w)
                        color = RGBA(rgb.red, rgb.green, rgb.blue, 1) * color.w
                    }
                    return Vertex(point: position(u, v), color: color)
                }

                var prior = (0...steps).map { vertex($0, 0) }
                for y in 1...steps {
                    let current = (0...steps).map { vertex($0, y) }
                    for x in 0..<steps {
                        rasterizer.draw(prior[x], prior[x + 1], current[x])
                        rasterizer.draw(current[x], prior[x + 1], current[x + 1])
                        guard !rasterizer.exhausted else { return nil }
                    }
                    prior = current
                }
            }
        }
        return rasterizer.image()
    }
}
