import Foundation
import SwiftUI

// Models only the Mirror shapes already consumed by AnimationTiming.swift.
// The imported scalar/vector fixture supports the actual production Spring.
// These local declarations intentionally shadow the fixture's empty Animation
// shape. No native renderer, SDK ABI, or undocumented Mirror layout is tested.
public struct Animation {
    let base: Any

    public static var `default`: Animation { linear(duration: 0.35) }

    struct Curve { let duration: Double }
    struct Delay { let animation: Any; let delay: Double }
    struct Speed { let animation: Any; let speed: Double }
    struct Repeat {
        let animation: Any
        let repeatCount: Int?
        let autoreverses: Bool
    }
    struct ResponseSpring { let response: Double; let dampingFraction: Double }

    static func linear(duration: Double) -> Animation {
        Animation(base: Curve(duration: duration))
    }

    func delay(_ delay: Double) -> Animation {
        Animation(base: Delay(animation: base, delay: delay))
    }

    func speed(_ speed: Double) -> Animation {
        Animation(base: Speed(animation: base, speed: speed))
    }

    func repeatCount(_ count: Int, autoreverses: Bool = true) -> Animation {
        Animation(base: Repeat(animation: base, repeatCount: count, autoreverses: autoreverses))
    }

    func repeatForever(autoreverses: Bool = true) -> Animation {
        Animation(base: Repeat(animation: base, repeatCount: nil, autoreverses: autoreverses))
    }
}

// Needed only to typecheck the production completion criteria and overloads;
// no timer/callback assertion in this fixture uses these stand-ins.
public struct Transaction {
    var animation: Animation?
    var disablesAnimations = false
}

func withAnimation<Result>(_ animation: Animation?, _ body: () throws -> Result) rethrows -> Result {
    try body()
}

@main
struct AnimationTimingHostTest {
    static func main() {
        var failures: [String] = []
        var count = 0
        func check(_ actual: Double, _ expected: Double, _ title: String) {
            count += 1
            if expected.isInfinite ? actual != expected :
                (!actual.isFinite || abs(actual - expected) > 1e-12) {
                failures.append("\(title): actual=\(actual), expected=\(expected)")
            }
        }

        // Apple's repeatCount documentation (iOS 13+) counts each reverse
        // leg toward the requested count; one repetition is forward only.
        // https://developer.apple.com/documentation/swiftui/animation/repeatcount(_:autoreverses:).md
        let unit = Animation.linear(duration: 0.25)
        for repeats in 1...4 {
            for reverses in [false, true] {
                let animation = unit.repeatCount(repeats, autoreverses: reverses)
                check(animation.estimatedDuration(), 0.25 * Double(repeats),
                      "repeat \(repeats) autoreverses=\(reverses)")
                check(animation.estimatedDuration(.removed), 0.25 * Double(repeats),
                      "removed repeat \(repeats) autoreverses=\(reverses)")
            }
        }
        check(unit.repeatCount(3).speed(2).delay(0.125).estimatedDuration(),
              0.5, "repeat, speed, delay")
        check(unit.delay(0.125).repeatCount(3).speed(2).estimatedDuration(),
              0.5625, "delay, repeat, speed")
        check(unit.repeatCount(2).repeatCount(3).estimatedDuration(),
              1.5, "nested finite repeats")
        check(unit.delay(0.06).speed(2).estimatedDuration(), 0.155, "delay then speed")
        check(unit.speed(2).delay(0.06).estimatedDuration(), 0.185, "speed then delay")
        check(unit.repeatForever().estimatedDuration(), .infinity, "endless")
        check(unit.repeatForever(autoreverses: false).delay(1).speed(2).estimatedDuration(),
              .infinity, "nested endless")

        let response = 0.3
        let damping = 0.4
        let spring = Spring(response: response, dampingRatio: damping)
        let animation = Animation(base: Animation.ResponseSpring(response: response,
                                                                   dampingFraction: damping))
        let removed = max(spring.duration, spring.settlingDuration)
        check(animation.estimatedDuration(), spring.duration, "logical spring")
        check(animation.estimatedDuration(.removed), removed, "removed spring")
        check(animation.repeatCount(3).estimatedDuration(), spring.duration * 3, "logical spring repeat")
        check(animation.repeatCount(3).estimatedDuration(.removed), removed * 3, "removed spring repeat")
        check(Animation(base: "unknown").estimatedDuration(), 0.35, "unknown fallback")

        if failures.isEmpty {
            print("ANIMATION_TIMING_HOST_PASS count=\(count) native_mirror=not-tested")
        } else {
            for failure in failures { print(failure) }
            print("ANIMATION_TIMING_HOST_FAIL count=\(failures.count)/\(count)")
            exit(1)
        }
    }
}
