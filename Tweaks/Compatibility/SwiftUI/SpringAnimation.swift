import SwiftUI

public extension Animation {
    static func spring(_ spring: Spring, blendDuration: TimeInterval = 0) -> Animation {
        .spring(response: spring.response, dampingFraction: spring.dampingRatio, blendDuration: blendDuration)
    }

    static func interpolatingSpring(_ spring: Spring, initialVelocity: Double = 0) -> Animation {
        .interpolatingSpring(mass: spring.mass, stiffness: spring.stiffness,
                             damping: spring.damping, initialVelocity: initialVelocity)
    }
}
