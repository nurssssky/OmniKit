import CoreGraphics
#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

extension Double: Animatable {
    public var animatableData: Double {
        get { self }
        set { self = newValue }
    }
}

extension CGFloat: Animatable {
    public var animatableData: CGFloat {
        get { self }
        set { self = newValue }
    }
}
