import Foundation

// Only the existing RGBColorSpace declaration is needed on Linux.
public struct Color {
    public enum RGBColorSpace { case sRGB, sRGBLinear, displayP3 }
}

@main
enum ColorResolveHostTests {
    static func main() {
        var count = 0
        var failed = 0
        func check(_ condition: Bool, _ label: String) {
            count += 1
            if !condition { print("FAIL: \(label)"); failed += 1 }
        }
        let neutral: [Float] = [0, 0.001, 0.04, 0.5, 1, 1.5, 1e4, 1e16, 1.10e16, 1.15e16, 1.17e16]
        for magnitude in neutral {
            for sign: Float in [1, -1] {
                let v = sign * magnitude
                // P3 and sRGB share a D65 white point and transfer curve.
                // A neutral axis therefore remains neutral under conversion,
                // including when the linear result is outside [0, 1].
                let expected = Color.Resolved(red: v, green: v, blue: v)
                let actual = Color.Resolved(colorSpace: .displayP3, red: v, green: v, blue: v)
                let linear = expected.linearRed
                precondition(linear.isFinite)
                for (i, channel) in [actual.linearRed, actual.linearGreen, actual.linearBlue].enumerated() {
                    check(channel.isFinite && abs(channel - linear) <= 2 * linear.ulp,
                          "neutral \(v) channel \(i): expected \(linear), got \(channel)")
                }
                check(actual.opacity == 1, "default alpha")
            }
        }

        // Independent double-precision reference via XYZ D65, not the
        // rounded direct P3->sRGB coefficients used by the provider.
        // W3C CSS Color 4 (2022 CR), section "Sample code for color conversions":
        // https://www.w3.org/TR/2022/CR-css-color-4-20220705/#color-conversion-code
        let p3ToXYZ: [[Double]] = [
            [0.4865709486482162, 0.26566769316909306, 0.1982172852343625],
            [0.2289745640697488, 0.6917385218365064, 0.079286914093745],
            [0, 0.04511338185890264, 1.043944368900976]
        ]
        let xyzToSRGB: [[Double]] = [
            [3.2409699419045226, -1.537383177570094, -0.4986107602930034],
            [-0.9692436362808796, 1.8759675015077202, 0.04155505740717559],
            [0.05563007969699366, -0.20397695888897652, 1.0569715142428786]
        ]
        func apply(_ m: [[Double]], _ values: [Double]) -> [Double] {
            m.map { row in zip(row, values).reduce(0) { $0 + $1.0 * $1.1 } }
        }
        let swatches: [[Float]] = [
            [1,0,0], [0,1,0], [0,0,1], [0.8,0.3,0.5],
            [1.5,-0.1,0.04], [-0.5,0.7,1.3],
            [1.15e16,1.10e16,1.04e16], [1.12e16,1.16e16,1.15e16],
            [-1.15e16,-1.10e16,-1.04e16], [-1.12e16,-1.16e16,-1.15e16]
        ]
        for c in swatches {
            // The common transfer curve is already evaluated by the sRGB
            // constructor; the reference independently isolates the matrix.
            let shared = Color.Resolved(red: c[0], green: c[1], blue: c[2])
            let inputs = [shared.linearRed, shared.linearGreen, shared.linearBlue].map(Double.init)
            let expected = apply(xyzToSRGB, apply(p3ToXYZ, inputs))
            let actual = Color.Resolved(colorSpace: .displayP3, red: c[0], green: c[1], blue: c[2],
                                        opacity: 0.25)
            for (i, pair) in zip([actual.linearRed, actual.linearGreen, actual.linearBlue], expected).enumerated() {
                let (channel, target) = pair
                precondition(abs(target) <= Double(Float.greatestFiniteMagnitude))
                check(channel.isFinite && abs(Double(channel) - target) <= 5e-7 * max(1, abs(target)),
                      "matrix \(c) channel \(i): expected \(target), got \(channel)")
            }
            check(actual.opacity == 0.25, "matrix preserves alpha")
        }
        // A truly out-of-representation result still overflows. Do not
        // clamp valid extended components or conceal an unrepresentable one.
        for sign: Float in [1, -1] {
            let red = sign * 1.17e16
            let shared = Color.Resolved(red: red, green: 0, blue: 0)
            let expected = apply(xyzToSRGB, apply(p3ToXYZ, [Double(shared.linearRed), 0, 0]))
            precondition(abs(expected[0]) > Double(Float.greatestFiniteMagnitude))
            let actual = Color.Resolved(colorSpace: .displayP3, red: red, green: 0, blue: 0)
            check(actual.linearRed.isInfinite && actual.linearRed.sign == red.sign, "true overflow retained")
            check(actual.linearGreen.isFinite && actual.linearBlue.isFinite, "other channels remain finite")
        }
        if failed > 0 { print("COLOR_RESOLVE_HOST_FAIL \(failed)/\(count)"); exit(1) }
        print("COLOR_RESOLVE_HOST_PASS checks=\(count) neutral=extended matrix=xyz_reference")
    }
}
