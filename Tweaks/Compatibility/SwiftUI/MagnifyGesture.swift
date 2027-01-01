import SwiftUI

// iOS 16's MagnificationGesture exposes only the scale. It has no location
// sample or velocity. Keep the extra fields neutral for this legacy gesture.
public struct MagnifyGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var magnification: CGFloat
        public var velocity: CGFloat
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
    }

    public var minimumScaleDelta: CGFloat

    public init(minimumScaleDelta: CGFloat = 0.01) {
        self.minimumScaleDelta = minimumScaleDelta
    }

    public var body: _MapGesture<MagnificationGesture, Value> {
        MagnificationGesture(minimumScaleDelta: minimumScaleDelta).map { scale in
            Value(time: Date(), magnification: scale, velocity: 0, startAnchor: .center, startLocation: .zero)
        }
    }
}
