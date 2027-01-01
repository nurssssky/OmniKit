import SwiftUI

public struct BlurReplaceTransition: Transition {
    public struct Configuration: Equatable, Sendable {
        private let growOnRemoval: Bool

        public static let downUp = Self(growOnRemoval: false)
        public static let upUp = Self(growOnRemoval: true)
    }

    public var configuration: Configuration

    public init(configuration: Configuration = .downUp) {
        self.configuration = configuration
    }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        let grow = configuration == .upUp && phase == .didDisappear
        content.scaleEffect(phase.isIdentity ? 1 : (grow ? 1.1 : 0.9))
            .blur(radius: phase.isIdentity ? 0 : 8)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}
