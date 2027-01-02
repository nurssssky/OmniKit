import Foundation

// These types transport the real Resolved value unchanged; the production
// mix method, its public Double fraction and both color transforms run as-is.
public struct Color {
    public enum RGBColorSpace { case sRGB, sRGBLinear, displayP3 }
    private let value: () -> Resolved
    init(_ value: Resolved) { self.value = { value } }
    init(uiColor: UIColor) { value = uiColor.value }
    func resolve(in environment: EnvironmentValues) -> Resolved { value() }
}
public enum Gradient {
    public enum ColorSpace { case device, perceptual }
}
enum ColorScheme {
    case light
    init?(_ style: Int) { self = .light }
}
struct EnvironmentValues { var colorScheme = ColorScheme.light }
struct Traits { var userInterfaceStyle = 0 }
struct UIColor {
    let value: () -> Color.Resolved
    init(cgColor: Color.Resolved) { value = { cgColor } }
    init(_ provider: @escaping (Traits) -> UIColor) { value = { provider(Traits()).value() } }
}
extension Color.Resolved { var cgColor: Self { self } }

@main
enum ColorMixHostTests {
    static func main() {
        var count = 0
        var failed = 0
        func check(_ condition: Bool, _ label: String) {
            count += 1
            if !condition { print("FAIL: \(label)"); failed += 1 }
        }
        let clear = Color(.init(red: 0, green: 0, blue: 0, opacity: 0))
        let opaque = Color(.init(red: 1, green: 1, blue: 1))
        let black = Color(.init(red: 0, green: 0, blue: 0))
        let env = EnvironmentValues()
        let delta = 0x1p-30 as Double
        for space in [Gradient.ColorSpace.device, .perceptual] {
            func mix(_ a: Color, _ b: Color, _ f: Double) -> Color.Resolved {
                a.mix(with: b, by: f, in: space).resolve(in: env)
            }
            // Both complements are exact in Double, but Float(1 - delta) is 1.
            let fade = mix(opaque, clear, 1 - delta)
            let reverse = mix(clear, opaque, delta)
            check(fade.opacity == Float(delta), "nonzero alpha near 1 in \(space): \(fade.opacity)")
            check(abs(fade.red - 1) < 0.00001, "fade keeps visible white in \(space)")
            check(abs(fade.red - reverse.red) < 0.00001 && fade.opacity == reverse.opacity,
                  "swap and complement in \(space)")

            // Relative alpha weights should be about half each, not all black.
            let faintBlack = Color(.init(red: 0, green: 0, blue: 0, opacity: Float(delta)))
            let balanced = mix(opaque, faintBlack, 1 - delta)
            let control = mix(opaque, black, 0.5)
            if space == .device {
                check(abs(control.red - 0.5) < 0.00001, "ordinary encoded neutral midpoint")
            } else {
                check(abs(control.linearRed - 0.125) < 0.00001, "ordinary perceptual neutral midpoint")
            }
            check(balanced.opacity == Float(delta + delta * (1 - delta)), "weighted alpha in \(space)")
            check(abs(balanced.red - control.red) < 0.00001, "weighted color in \(space)")

            // Every input and the true output alpha are representable; only
            // the individual premultiplied terms fall below Float's range.
            let tiny = Float.leastNonzeroMagnitude
            let tinyWhite = Color(.init(red: 1, green: 1, blue: 1, opacity: tiny))
            let tinyBlack = Color(.init(red: 0, green: 0, blue: 0, opacity: tiny))
            let tinyMid = mix(tinyWhite, tinyBlack, 0.5)
            check(tinyMid.opacity == tiny, "equal subnormal alpha in \(space)")
            check(abs(tinyMid.red - control.red) < 0.00001, "equal subnormal color in \(space)")
            let swatch = Color(.init(colorSpace: .sRGBLinear, red: 1.2, green: -0.07, blue: 0.33))
            let moderate = mix(swatch, clear, 0.75)
            check(moderate.opacity == 0.25, "ordinary fade alpha in \(space)")
            check(abs(moderate.linearRed - 1.2) < 0.00002
                && abs(moderate.linearGreen + 0.07) < 0.00002
                && abs(moderate.linearBlue - 0.33) < 0.00002, "extended color fade in \(space)")
            check(mix(clear, clear, 0.5) == clear.resolve(in: env), "both transparent in \(space)")
            check(mix(opaque, clear, 0) == opaque.resolve(in: env), "first endpoint in \(space)")
            check(mix(opaque, clear, 1) == clear.resolve(in: env), "last endpoint in \(space)")
        }
        if failed > 0 { print("COLOR_MIX_HOST_FAIL \(failed)/\(count)"); exit(1) }
        print("COLOR_MIX_HOST_PASS checks=\(count) fraction=Double alpha=normalized")
    }
}
