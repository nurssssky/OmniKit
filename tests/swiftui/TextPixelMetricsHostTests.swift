import Foundation

@main
struct TextPixelMetricsHostTests {
    static func main() {
        var cases = 0
        var state: UInt64 = 12345
        for count in 0...128 {
            var bytes = [UInt8]()
            for _ in 0..<(count * 4) {
                state = state &* 6364136223846793005 &+ 1
                bytes.append(UInt8(truncatingIfNeeded: state >> 32))
            }
            let pixels = TextPixels(width: count, height: 1, rgba: bytes)
            var expectedDarkness: Double = 0
            var expectedColors = [0, 0, 0]
            for i in 0..<count {
                let rgb = bytes[(4 * i)..<(4 * i + 3)].map(Int.init)
                expectedDarkness += Double(255 - rgb.min()!)
                for color in 0..<3 {
                    let others = (0..<3).filter { $0 != color }
                    if others.allSatisfy({ rgb[color] - rgb[$0] >= 35 }) {
                        expectedColors[color] += 1
                    }
                }
            }
            precondition(pixels.darkness == expectedDarkness)
            cases += 1
            for primary in 0..<3 {
                precondition(pixels.colorPixels(primary) == expectedColors[primary])
                cases += 1
            }
        }
        // Exactly the inclusive threshold, just below, plus alpha differences.
        let threshold = TextPixels(width: 3, height: 1, rgba: [100, 65, 65, 0, 100, 66, 65, 255, 255, 220, 220, 1])
        precondition(threshold.colorPixels(0) == 2)
        precondition(threshold.colorPixels(1) == 0 && threshold.colorPixels(2) == 0)
        precondition(threshold.darkness == Double(190 + 190 + 35))
        print("TEXT_PIXEL_METRICS_HOST_PASS cases=\(cases + 4) native_pixels=not-tested")
    }
}
