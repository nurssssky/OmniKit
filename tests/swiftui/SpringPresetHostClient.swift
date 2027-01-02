import SpringPresetProvider

// Separate client: do not make a local Spring extension or duplicate its solver.
@main
struct SpringPresetHostClient {
    static func main() {
        var count = 0
        func check(_ actual: Spring, _ duration: Double, _ bounce: Double) {
            let expected = Spring(duration: duration, bounce: bounce)
            precondition(actual == expected)
            count += 1
        }
        check(.smooth, 0.5, 0)
        check(.snappy, 0.5, 0.15)
        check(.bouncy, 0.5, 0.3)
        check(.smooth(), 0.5, 0)
        check(.snappy(), 0.5, 0.15)
        check(.bouncy(), 0.5, 0.3)
        check(.smooth(extraBounce: -0.3), 0.5, -0.3)
        check(.snappy(extraBounce: -0.15), 0.5, 0)
        check(.bouncy(extraBounce: -0.3), 0.5, 0)
        check(.smooth(duration: 1.25), 1.25, 0)
        check(.snappy(duration: 1.25), 1.25, 0.15)
        check(.bouncy(duration: 1.25), 1.25, 0.3)
        let presets: [(Double, (Double, Double) -> Spring)] = [
            (0, Spring.smooth(duration:extraBounce:)),
            (0.15, Spring.snappy(duration:extraBounce:)),
            (0.3, Spring.bouncy(duration:extraBounce:))
        ]
        for (base, preset) in presets {
            for duration in [0.1, 0.5, 2.0] {
                for extra in [-1.0, -0.25, 0, 0.125, 1.25] {
                    check(preset(duration, extra), duration, base + extra)
                }
            }
        }
        print("SPRING_PRESET_SOURCE_CLIENT_PASS cases=\(count)")
    }
}
