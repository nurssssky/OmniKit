import SwiftUI
import UIKit

extension Color.Resolved {
    // Oklab uses the cube roots of LMS responses. Signed cube roots also
    // cover extended sRGB colors with negative components.
    var oklab: SIMD3<Float> {
        let r = linearRed, g = linearGreen, b = linearBlue
        let l = cbrtf(0.41222147*r + 0.53633254*g + 0.05144599*b)
        let m = cbrtf(0.21190350*r + 0.68069955*g + 0.10739696*b)
        let s = cbrtf(0.08830246*r + 0.28171884*g + 0.62997870*b)
        return SIMD3(0.21045426*l + 0.79361779*m - 0.00407205*s,
                     1.97799850*l - 2.42859221*m + 0.45059371*s,
                     0.02590404*l + 0.78277177*m - 0.80867577*s)
    }

    init(oklab: SIMD3<Float>, opacity: Float) {
        let lightness = oklab.x, a = oklab.y, b = oklab.z
        func cube(_ value: Float) -> Float { value * value * value }
        let l = cube(lightness + 0.39633778*a + 0.21580376*b)
        let m = cube(lightness - 0.10556135*a - 0.06385417*b)
        let s = cube(lightness - 0.08948418*a - 1.29148555*b)
        self.init(colorSpace: .sRGBLinear,
                  red: 4.07674166*l - 3.30771159*m + 0.23096993*s,
                  green: -1.26843800*l + 2.60975740*m - 0.34131940*s,
                  blue: -0.00419609*l - 0.70341861*m + 1.70761470*s,
                  opacity: opacity)
    }

    fileprivate func mixed(with other: Self, by fraction: Double, perceptual: Bool) -> Self {
        // Form the complementary weights before narrowing. A Double below
        // one may round to Float(1), erasing the only opaque contribution.
        let left = Double(opacity) * (1 - fraction)
        let right = Double(other.opacity) * fraction
        let alpha = left + right
        guard alpha > 0 else { return Self(red: 0, green: 0, blue: 0, opacity: 0) }
        let lhs = perceptual ? oklab : SIMD3(red, green, blue)
        let rhs = perceptual ? other.oklab : SIMD3(other.red, other.green, other.blue)
        // Each premultiplied term can underflow in Float even when their sum
        // is representable (e.g. two equal least-subnormal alphas at 50%).
        let components = SIMD3<Float>(
            SIMD3<Double>(lhs) * (left / alpha) + SIMD3<Double>(rhs) * (right / alpha)
        )
        if perceptual {
            return Self(oklab: components, opacity: Float(alpha))
        }
        return Self(red: components.x, green: components.y, blue: components.z, opacity: Float(alpha))
    }
}

public extension Color {
    func mix(with other: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace = .perceptual) -> Color {
        guard fraction > 0 else { return self }
        guard fraction < 1 else { return other }
        let perceptual = colorSpace == .perceptual
        return Color(uiColor: UIColor { traits in
            var environment = EnvironmentValues()
            environment.colorScheme = ColorScheme(traits.userInterfaceStyle) ?? .light
            let lhs = self.resolve(in: environment)
            let rhs = other.resolve(in: environment)
            return UIColor(cgColor: lhs.mixed(with: rhs, by: fraction, perceptual: perceptual).cgColor)
        })
    }
}
