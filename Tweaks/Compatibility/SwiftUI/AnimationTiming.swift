import SwiftUI

// SwiftUI 16 exposes a custom mirror but no completion listener. Estimate
// elapsed time from known animator fields without relying on memory offsets.
// Unknown representations use the standard iOS 16 transition duration.
extension Animation {
    func estimatedDuration(_ criteria: AnimationCompletionCriteria = .logicallyComplete) -> TimeInterval {
        guard let base = Mirror(reflecting: self).descendant("base") else { return 0.35 }
        return Self.duration(of: base, criteria: criteria, depth: 0)
    }

    private static func duration(of base: Any, criteria: AnimationCompletionCriteria, depth: Int) -> TimeInterval {
        guard depth < 16 else { return 0.35 }
        let mirror = Mirror(reflecting: base)
        if let nested = mirror.descendant("animation") {
            let time = duration(of: nested, criteria: criteria, depth: depth + 1)
            if let delay = mirror.descendant("delay") as? Double { return max(0, time + delay) }
            if let speed = mirror.descendant("speed") as? Double { return speed > 0 ? time / speed : .infinity }
            if mirror.descendant("autoreverses") is Bool {
                guard let count = mirror.descendant("repeatCount", 0) as? Int else { return .infinity }
                // SwiftUI's repeatCount counts individual traversals,
                // including a traversal in the opposite direction.
                return time * Double(max(0, count))
            }
            return time
        }
        if let time = mirror.descendant("duration") as? Double { return max(0, time) }
        if let response = mirror.descendant("response") as? Double,
           let ratio = mirror.descendant("dampingFraction") as? Double {
            let spring = Spring(response: response, dampingRatio: ratio)
            return criteria == .removed ? max(spring.duration, spring.settlingDuration) : spring.duration
        }
        if let mass = mirror.descendant("mass") as? Double,
           let stiffness = mirror.descendant("stiffness") as? Double,
           let damping = mirror.descendant("damping") as? Double {
            let spring = Spring(mass: mass, stiffness: stiffness, damping: damping, allowOverDamping: true)
            let velocity = mirror.descendant("_initialVelocity", "wrappedValue", "valuePerSecond") as? Double ?? 0
            return spring.settlingDuration(target: 1.0, initialVelocity: velocity,
                                           epsilon: criteria == .removed ? 0.001 : 0.01)
        }
        return 0.35
    }
}
