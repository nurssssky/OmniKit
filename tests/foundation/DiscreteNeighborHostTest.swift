// Swift 5.8 corelibs has no FormatStyle. Only its protocol surface is
// stood in; floating-point, integer, Duration, Date, and the methods under
// test are the real Swift/Foundation representations and provider code.
import Foundation

public protocol FormatStyle: Codable, Hashable {
    associatedtype FormatInput
    associatedtype FormatOutput
    func format(_ value: FormatInput) -> FormatOutput
}

// Intentionally omit input(before:) and input(after:). These clients need
// the constrained extension to satisfy the protocol requirements.
private struct FloatProbe<T: FloatingPoint>: DiscreteFormatStyle {
    func format(_ value: T) -> T { value }
    func discreteInput(before value: T) -> T? { nil }
    func discreteInput(after value: T) -> T? { nil }
}

private struct IntegerProbe<T: FixedWidthInteger>: DiscreteFormatStyle {
    func format(_ value: T) -> T { value }
    func discreteInput(before value: T) -> T? { nil }
    func discreteInput(after value: T) -> T? { nil }
}

private struct DurationProbe: DiscreteFormatStyle {
    func format(_ value: Duration) -> Duration { value }
    func discreteInput(before value: Duration) -> Duration? { nil }
    func discreteInput(after value: Duration) -> Duration? { nil }
}

private struct DateProbe: DiscreteFormatStyle {
    func format(_ value: Date) -> Date { value }
    func discreteInput(before value: Date) -> Date? { nil }
    func discreteInput(after value: Date) -> Date? { nil }
}

// Explicit custom neighbors must still win over the defaults when a
// generic caller uses the style's protocol witnesses.
private struct TwoStepProbe: DiscreteFormatStyle {
    func format(_ value: Int) -> Int { value }
    func discreteInput(before value: Int) -> Int? { nil }
    func discreteInput(after value: Int) -> Int? { nil }
    func input(before value: Int) -> Int? { value >= Int.min + 2 ? value - 2 : nil }
    func input(after value: Int) -> Int? { value <= Int.max - 2 ? value + 2 : nil }
}

private func neighbors<S: DiscreteFormatStyle>(_ style: S, _ value: S.FormatInput) -> (S.FormatInput?, S.FormatInput?) {
    (style.input(before: value), style.input(after: value))
}

@main
struct DiscreteNeighborHostTest {
    static func main() {
        var checks = 0
        var failures = 0
        func check(_ condition: Bool, _ label: String) {
            checks += 1
            if !condition { failures += 1; print("FAIL: \(label)") }
        }
        func expect<S: DiscreteFormatStyle>(_ style: S, _ value: S.FormatInput,
                                            _ before: S.FormatInput?, _ after: S.FormatInput?,
                                            _ label: String) where S.FormatInput: Equatable {
            let actual = neighbors(style, value)
            check(actual.0 == before, label + " previous")
            check(actual.1 == after, label + " next")
        }

        // Check real bit-level floating-point neighbors at the asymmetric
        // power-of-two spacing, subnormal/normal boundary, both signed zeros,
        // extremes and NaN. Infinity is reachable from the greatest finite
        // magnitude but has no neighbor in the outward direction.
        func checkFloat<T: BinaryFloatingPoint>(_ type: T.Type) {
            let style = FloatProbe<T>()
            let z = T.zero, tiny = T.leastNonzeroMagnitude, normal = T.leastNormalMagnitude
            let big = T.greatestFiniteMagnitude, inf = T.infinity, nan = T.nan
            let one: T = 1, two: T = 2
            let k = one.ulp
            func verify(_ value: T, _ before: T?, _ after: T?) {
                expect(style, value, before, after, "\(T.self) \(value)")
            }
            verify(-inf, nil, -big)
            verify(-big, -inf, -big + big.ulp)
            verify(-two, -two - two.ulp, -two + k)
            verify(-one, -one - k, -one + k / 2)
            verify(-normal, -normal - tiny, -normal + tiny)
            verify(-tiny, -tiny - tiny, z)
            verify(-z, -tiny, tiny)
            verify(z, -tiny, tiny)
            verify(tiny, z, tiny + tiny)
            verify(normal, normal - tiny, normal + tiny)
            verify(one, one - k / 2, one + k)
            verify(two, two - k, two + two.ulp)
            verify(big, big - big.ulp, inf)
            verify(inf, big, nil)
            verify(nan, nil, nil)
            // Sign of the zero reached from a subnormal is observable.
            check(neighbors(style, -tiny).1?.sign == .minus, "\(T.self) minus-zero")
            check(neighbors(style, tiny).0?.sign == .plus, "\(T.self) plus-zero")
            check(neighbors(style, T.signalingNaN).0 == nil && neighbors(style, T.signalingNaN).1 == nil,
                  "\(T.self) signaling NaN has no neighbors")
        }
        checkFloat(Float16.self)
        checkFloat(Float.self)
        checkFloat(Double.self)
        #if arch(x86_64)
        checkFloat(Float80.self)
        #endif

        // Every standard fixed-width width/signedness uses its own true
        // min/max and no overflow; test dispatch with a generic client.
        func checkInteger<T: FixedWidthInteger>(_ type: T.Type) {
            let style = IntegerProbe<T>()
            expect(style, T.min, nil, T.min + 1, "\(T.self) min")
            expect(style, T.min + 1, T.min, T.min + 2, "\(T.self) min+1")
            expect(style, T.max - 1, T.max - 2, T.max, "\(T.self) max-1")
            expect(style, T.max, T.max - 1, nil, "\(T.self) max")
            expect(style, T(13), T(12), T(14), "\(T.self) interior")
        }
        checkInteger(Int8.self)
        checkInteger(UInt8.self)
        checkInteger(Int16.self)
        checkInteger(UInt16.self)
        checkInteger(Int32.self)
        checkInteger(UInt32.self)
        checkInteger(Int64.self)
        checkInteger(UInt64.self)
        checkInteger(Int.self)
        checkInteger(UInt.self)
        for value in (Int16(Int8.min) + 1)...(Int16(Int8.max) - 1) {
            let x = Int8(value)
            expect(IntegerProbe<Int8>(), x, Int8(value - 1), Int8(value + 1), "Int8 exhaustive \(value)")
        }
        for value in UInt16(1)..<UInt16(UInt8.max) {
            expect(IntegerProbe<UInt8>(), UInt8(value), UInt8(value - 1), UInt8(value + 1), "UInt8 exhaustive \(value)")
        }

        // Duration steps by one attosecond, not a double approximation.
        // Compare independently constructed neighboring values including
        // carry/borrow through seconds and the Foundation whole-second limits.
        func duration(_ seconds: Int64 = 0, _ attoseconds: Int64 = 0) -> Duration {
            Duration(secondsComponent: seconds, attosecondsComponent: attoseconds)
        }
        let lastAttosecond: Int64 = 999_999_999_999_999_999
        let min = Int64.min, max = Int64.max
        for (value, before, after): (Duration, Duration?, Duration?) in [
            (duration(), duration(0, -1), duration(0, 1)),
            (duration(0, 1), duration(), duration(0, 2)),
            (duration(0, -1), duration(0, -2), duration()),
            (duration(1), duration(0, lastAttosecond), duration(1, 1)),
            (duration(0, lastAttosecond), duration(0, lastAttosecond - 1), duration(1)),
            (duration(-1), duration(-1, -1), duration(0, -lastAttosecond)),
            (duration(0, -lastAttosecond), duration(-1), duration(0, -lastAttosecond + 1)),
            (duration(min), nil, duration(min + 1, -lastAttosecond)),
            (duration(min + 1, -lastAttosecond), duration(min), duration(min + 1, -lastAttosecond + 1)),
            (duration(max), duration(max - 1, lastAttosecond), nil),
            (duration(max - 1, lastAttosecond), duration(max - 1, lastAttosecond - 1), duration(max))
        ] { expect(DurationProbe(), value, before, after, "Duration \(value)") }

        let past = Date.distantPast.timeIntervalSinceReferenceDate
        let future = Date.distantFuture.timeIntervalSinceReferenceDate
        for value in [past, past.nextUp, -1, 0, 1, future.nextDown, future] {
            expect(DateProbe(), Date(timeIntervalSinceReferenceDate: value),
                   value > past ? Date(timeIntervalSinceReferenceDate: value.nextDown) : nil,
                   value < future ? Date(timeIntervalSinceReferenceDate: value.nextUp) : nil,
                   "Date \(value)")
        }
        expect(TwoStepProbe(), 5, 3, 7, "overridden defaults")

        guard failures == 0 else { print("\(failures)/\(checks) failed"); exit(1) }
        print("PASS: \(checks) discrete neighbor checks (Linux, FormatStyle protocol stand-in)")
    }
}
