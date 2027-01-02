import Foundation

// Only the SwiftUI value shapes and closure capture are stand-ins. The
// count/span and direct-length overloads compile from production unchanged.
public protocol View {}
public enum Axis {
    case horizontal, vertical
    public struct Set: OptionSet {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let horizontal = Self(rawValue: 1)
        public static let vertical = Self(rawValue: 2)
    }
}
public struct Alignment: Equatable {
    let value: Int
    public static let center = Self(value: 0)
    public static let leading = Self(value: 1)
}
private struct HostContent: View {}
private struct HostFrame: View {
    let axes: Axis.Set
    let alignment: Alignment
    let length: (CGFloat, Axis) -> CGFloat
}
public extension View {
    func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center,
                                _ length: @escaping (CGFloat, Axis) -> CGFloat) -> some View {
        HostFrame(axes: axes, alignment: alignment, length: length)
    }
}

@main
struct ContainerRelativeFrameHostTests {
    static func main() {
        var failures: [String] = []
        var checks = 0
        func check(_ condition: Bool, _ defect: String) {
            checks += 1
            if !condition { failures.append(defect) }
        }
        func raw(_ size: CGFloat, _ count: Int, _ span: Int, _ spacing: CGFloat) -> CGFloat {
            let frame = HostContent().containerRelativeFrame([.horizontal, .vertical],
                count: count, span: span, spacing: spacing, alignment: .leading) as! HostFrame
            precondition(frame.axes == [.horizontal, .vertical] && frame.alignment == .leading)
            precondition(frame.length(size, .horizontal) == frame.length(size, .vertical)
                         || (frame.length(size, .horizontal).isNaN && frame.length(size, .vertical).isNaN))
            return frame.length(size, .horizontal)
        }
        func compare(_ result: CGFloat, _ expected: CGFloat, _ label: String) {
            let error = expected == 0 ? abs(result) : abs((result - expected) / expected)
            check(result.isFinite && error <= 1e-13, "\(label): got \(result), expected \(expected)")
        }

        // Ordinary dimensions against Apple's documented grid expression.
        for size in [CGFloat(0), 23.5, 100, 320, 1000] {
            for count in 1...8 {
                for span in 1...12 {
                    for spacing in [CGFloat(-12), -0.5, 0, 7.25, 30] {
                        let expected = ((size - spacing * CGFloat(count - 1)) / CGFloat(count))
                            * CGFloat(span) + CGFloat(span - 1) * spacing
                        let result = raw(size, count, span, spacing)
                        check(result.isFinite && abs(expected - result) <= 1e-10,
                              "ordinary grid size=\(size) count=\(count) span=\(span) spacing=\(spacing)")
                    }
                }
            }
        }

        // A full-span view occupies the container, irrespective of spacing.
        let huge = CGFloat.greatestFiniteMagnitude
        let tiny = CGFloat.leastNonzeroMagnitude
        for count in [1, 2, 4, Int.max] {
            for spacing in [huge, -huge, 0, 0x1p100] {
                for size in [CGFloat(0), 1, 320, tiny, huge] {
                    check(raw(size, count, count, spacing) == size,
                          "full span changed size=\(size), count=\(count), spacing=\(spacing)")
                }
            }
        }

        // Well-defined finite formula results despite overflowing intermediates.
        compare(raw(huge, 4, 3, huge / 2), huge * 0.625, "positive width after spacing-product overflow")
        compare(raw(100, 4, 1, huge), -huge * 0.75, "finite negative width before existing dimension clamp")
        compare(raw(0, Int.max, Int.max - 1, huge), -huge / CGFloat(Int.max), "adjacent huge count/span")
        compare(raw(huge, 1, 2, -huge), huge, "opposite-sign span beyond count")
        compare(raw(huge / 2, 3, Int.max, -huge / 2), huge / 2, "large extrapolation cancellation")
        compare(raw(huge, Int.max, 1, -1), huge / CGFloat(Int.max), "tiny positive span fraction")
        check(raw(tiny, 4, 3, 0) == tiny, "intermediate per-cell division underflow")
        check(raw(tiny, 2, 1, -tiny) == tiny, "two subnormal half shares")
        check(raw(3 * tiny, 2, 1, tiny) == tiny, "subnormal opposite shares")

        // Preserve invalid-count and nonfinite-result behavior. These are
        // controls for the existing source policy, not native layout claims.
        check(raw(10, 0, 1, 2) == 0 && raw(10, -1, 1, 2) == 0 &&
              raw(10, 1, 0, 2) == 0 && raw(10, 1, -1, 2) == 0, "invalid count/span")
        check(raw(10, 2, 2, .infinity).isNaN && raw(.nan, 2, 2, 0).isNaN,
              "nonfinite inputs changed policy")
        check(raw(huge, 1, 2, 0).isInfinite, "mathematically out-of-range result became finite")

        let whole = HostContent().containerRelativeFrame(.horizontal) as! HostFrame
        check(whole.axes == .horizontal && whole.alignment == .center &&
              whole.length(123, .horizontal) == 123, "whole length forwarding")

        if failures.isEmpty {
            print("CONTAINER_RELATIVE_FRAME_HOST_PASS checks=\(checks) ios_build=not-tested")
        } else {
            for failure in failures { print("CONTAINER_RELATIVE_FRAME_FAIL: \(failure)") }
            print("CONTAINER_RELATIVE_FRAME_FAILED failures=\(failures.count)/\(checks)")
            exit(1)
        }
    }
}
