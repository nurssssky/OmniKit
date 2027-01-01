import SwiftUI
import UIKit

extension SwiftUIClient {
    @MainActor
    static func verifyColors() {
        func close(_ value: Float, _ expected: Float, tolerance: Float = 0.0001, line: UInt = #line) {
            precondition(abs(value - expected) < tolerance, "\(value) differs from \(expected)", line: line)
        }
        let srgb = Color.Resolved(red: 0.5, green: 0.04, blue: 1.1, opacity: 0.25)
        close(srgb.linearRed, 0.21404114)
        close(srgb.linearGreen, 0.04 / 12.92)
        close(srgb.blue, 1.1)
        let linear = Color.Resolved(colorSpace: .sRGBLinear, red: 0.25, green: 0, blue: 1)
        close(linear.red, 0.53709873)
        var sample = linear
        for n in -10...30 {
            let channel = Float(n) / 20
            sample.red = channel
            sample.green = channel
            sample.blue = channel
            close(sample.red, channel)
            close(sample.green, channel)
            close(sample.blue, channel)
        }
        close(linear.linearRed, 0.25)
        let wide = Color.Resolved(colorSpace: .displayP3, red: 1, green: 0, blue: 0)
        close(wide.linearRed, 1.22494)
        close(wide.linearGreen, -0.042057)
        close(wide.linearBlue, -0.019638)
        let components = wide.cgColor.components!
        precondition(components.count == 4 && components[0] > 1 && components[1] < 0)
        sample.animatableData = srgb.animatableData
        precondition(sample == srgb && Set([linear, sample, srgb]).count == 2)
        var env = EnvironmentValues()
        let converted = Color(srgb).resolve(in: env)
        close(converted.linearRed, srgb.linearRed, tolerance: 0.001)
        close(converted.opacity, 0.25)
        let rendering = ImageRenderer(content: Rectangle().fill(sample).frame(width: 11, height: 7))
        precondition(rendering.uiImage?.size == CGSize(width: 11, height: 7))

        let black = Color.black, white = Color.white
        precondition(black.mix(with: white, by: 0) == black && black.mix(with: white, by: 1) == white)
        let device = black.mix(with: white, by: 0.5, in: .device).resolve(in: env)
        let perceived = black.mix(with: white, by: 0.5).resolve(in: env)
        close(device.red, 0.5, tolerance: 0.001)
        close(perceived.linearRed, 0.125, tolerance: 0.001)
        let fade = Color.clear.mix(with: white, by: 0.25).resolve(in: env)
        close(fade.opacity, 0.25)
        close(fade.red, 1, tolerance: 0.001)
        let dynamic = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
        let mixed = dynamic.mix(with: white, by: 0.5, in: .device)
        env.colorScheme = .light
        close(dynamic.resolve(in: env).green, 0)
        close(mixed.resolve(in: env).green, 0.5, tolerance: 0.001)
        env.colorScheme = .dark
        close(dynamic.resolve(in: env).green, 1)
        close(mixed.resolve(in: env).green, 1, tolerance: 0.001)
        print("SWIFTUI_COLORS_PASS extended=41 displayP3=ok alpha=0.25 dynamic=light,dark fill=11x7")
    }
}
