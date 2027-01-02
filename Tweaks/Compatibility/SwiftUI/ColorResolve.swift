import SwiftUI
import UIKit

private func linearComponent(_ value: Float) -> Float {
    let magnitude = abs(value)
    guard magnitude > 0.04045 else { return value / 12.92 }
    return copysign(pow((magnitude + 0.055) / 1.055, 2.4), value)
}

private func encodedComponent(_ value: Float) -> Float {
    let magnitude = abs(value)
    guard magnitude > 0.0031308 else { return value * 12.92 }
    return copysign(1.055 * pow(magnitude, 1 / 2.4) - 0.055, value)
}

public extension Color {
    @frozen
    struct Resolved: Hashable, Sendable {
        public var linearRed: Float
        public var linearGreen: Float
        public var linearBlue: Float
        public var opacity: Float

        public init(colorSpace: RGBColorSpace = .sRGB, red: Float, green: Float,
                    blue: Float, opacity: Float = 1) {
            self.opacity = opacity
            switch colorSpace {
            case .sRGBLinear:
                linearRed = red
                linearGreen = green
                linearBlue = blue
            case .displayP3:
                // Display P3 and sRGB share a transfer curve and white point.
                // Convert linear primaries, retaining out-of-gamut components.
                // Accumulate in Double before rounding each result. A
                // finite extended-range channel can overflow a Float matrix
                // term even when cancellation keeps the result representable.
                let r = Double(linearComponent(red)), g = Double(linearComponent(green))
                let b = Double(linearComponent(blue))
                linearRed = Float(1.2249402 * r - 0.2249402 * g)
                linearGreen = Float(-0.042057 * r + 1.042057 * g)
                linearBlue = Float(-0.0196376 * r - 0.078636 * g + 1.0982736 * b)
            default:
                linearRed = linearComponent(red)
                linearGreen = linearComponent(green)
                linearBlue = linearComponent(blue)
            }
        }

        public var red: Float {
            get { encodedComponent(linearRed) }
            set { linearRed = linearComponent(newValue) }
        }

        public var green: Float {
            get { encodedComponent(linearGreen) }
            set { linearGreen = linearComponent(newValue) }
        }

        public var blue: Float {
            get { encodedComponent(linearBlue) }
            set { linearBlue = linearComponent(newValue) }
        }

        public var cgColor: CGColor {
            let rgba = [CGFloat(linearRed), CGFloat(linearGreen), CGFloat(linearBlue), CGFloat(opacity)]
            return CGColor(colorSpace: Self.linearSpace, components: rgba)!
        }

        private static let linearSpace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

        // iOS 16 exposes the four resolved linear components as animation
        // vectors. Calibrate their common scale with opaque white (128 on
        // 16.7.16) instead of assuming that it is always one.
        fileprivate static let animationScale = _ColorMultiplyEffect(color: .white)
            .resolve(in: EnvironmentValues()).animatableData.first
    }

    init(_ resolved: Resolved) {
        self.init(.sRGBLinear, red: Double(resolved.linearRed), green: Double(resolved.linearGreen),
                  blue: Double(resolved.linearBlue), opacity: Double(resolved.opacity))
    }

    func resolve(in environment: EnvironmentValues) -> Resolved {
        // UIColor(Color) on iOS 16 resolves through the default environment,
        // even inside performAsCurrent. SwiftUI's own effect honors the
        // supplied environment and retains Display P3 and translucent colors.
        var value = Resolved(red: 0, green: 0, blue: 0)
        value.animatableData = _ColorMultiplyEffect(color: self).resolve(in: environment).animatableData
        return value
    }
}

extension Color.Resolved: ShapeStyle {
    public func _apply(to shape: inout _ShapeStyle_Shape) {
        Color(self)._apply(to: &shape)
    }
}

extension Color.Resolved: Animatable {
    public typealias AnimatableData = AnimatablePair<Float, AnimatablePair<Float, AnimatablePair<Float, Float>>>

    public var animatableData: AnimatableData {
        get {
            let scale = Self.animationScale
            return .init(linearRed * scale, .init(linearGreen * scale, .init(linearBlue * scale, opacity * scale)))
        }
        set {
            linearRed = newValue.first / Self.animationScale
            linearGreen = newValue.second.first / Self.animationScale
            linearBlue = newValue.second.second.first / Self.animationScale
            opacity = newValue.second.second.second / Self.animationScale
        }
    }
}
