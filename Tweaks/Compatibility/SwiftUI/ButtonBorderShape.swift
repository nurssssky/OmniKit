import SwiftUI

extension ButtonBorderShape: Shape {
    public func path(in rect: CGRect) -> Path {
        // The default Capsule style changed from circular to continuous.
        if self == .capsule { return Capsule(style: .continuous).path(in: rect) }
        let radius = min(customRadius ?? 8, max(0, min(rect.width, rect.height) / 2))
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
    }

    private var customRadius: CGFloat? {
        guard self != .automatic && self != .roundedRectangle else { return nil }
        // There is no radius accessor on iOS 16. Only accept reflected data
        // if recreating the public value proves that it is the requested style.
        let radius = Mirror(reflecting: self).descendant("guts", "roundedRectangle", "radius")
        guard let value = radius as? CGFloat, value.isFinite,
              self == .roundedRectangle(radius: value) else { return nil }
        return max(0, value)
    }
}

public extension Shape where Self == ButtonBorderShape {
    static var buttonBorder: ButtonBorderShape { .automatic }
}
