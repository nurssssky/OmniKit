// Swift 5.8 corelibs has Date but not Darwin's formatting overlay. The
// formatter spy records argument order only; it does not simulate ICU output.
import Foundation

public protocol FormatStyle {
    associatedtype FormatInput
    associatedtype FormatOutput
    func format(_ input: FormatInput) -> FormatOutput
}
extension Date {
    public enum RelativeFormatStyle {
        public enum Presentation: Int, Codable, Sendable { case numeric, named }
        public enum UnitsStyle: Int, Codable, Sendable { case wide, spellOut, abbreviated, narrow }
    }
    public enum ComponentsFormatStyle {
        public enum Field: Int, Codable, Sendable { case year, month, week, day, hour, minute, second }
    }
}
public enum FormatStyleCapitalizationContext: Int, Codable, Sendable {
    case unknown, beginningOfSentence, listItem, middleOfSentence, standalone
}
final class RelativeDateTimeFormatter {
    enum UnitsStyle { case full, spellOut, short, abbreviated }
    enum DateTimeStyle { case named, numeric }
    var locale: Locale?
    var calendar: Calendar?
    var unitsStyle: UnitsStyle = .full
    var dateTimeStyle: DateTimeStyle = .numeric
    var formattingContext: Formatter.Context = .unknown
    func localizedString(for date: Date, relativeTo reference: Date) -> String {
        "\(date.timeIntervalSinceReferenceDate.bitPattern):\(reference.timeIntervalSinceReferenceDate.bitPattern)"
    }
}

// A different display value is a day away, but the adjacent input is not.
private struct DayProbe: DiscreteFormatStyle {
    func format(_ date: Date) -> Int { Int(date.timeIntervalSinceReferenceDate / 86400) }
    func discreteInput(before date: Date) -> Date? { date.addingTimeInterval(-86400) }
    func discreteInput(after date: Date) -> Date? { date.addingTimeInterval(86400) }
}

@main
struct AnchoredDateHostTest {
    static func main() {
        var failures = 0
        var checks = 0
        func check(_ condition: Bool, _ label: String) {
            checks += 1
            if !condition { failures += 1; print("FAIL: \(label)") }
        }
        let day = DayProbe()
        for value in [-987654.5, 0, 123456.75, 721692800] {
            let date = Date(timeIntervalSinceReferenceDate: value)
            check(day.input(before: date)?.timeIntervalSinceReferenceDate == value.nextDown, "default previous Date \(value)")
            check(day.input(after: date)?.timeIntervalSinceReferenceDate == value.nextUp, "default next Date \(value)")
        }
        check(day.input(before: .distantPast) == nil, "past bound")
        check(day.input(after: .distantFuture) == nil, "future bound")

        // Fixed binary64 expected reference seconds. Calculated independently
        // via Python math.nextafter for the two Date and two ICU UDate losses.
        let cases: [(Double, Double, UInt64, UInt64)] = [
            (0, 0, 0xbea0000000000000, 0x3ea0000000000000),
            (0, 721692800, 0xbeb0000000000000, 0x3eb0000000000000),
            (-978307200, 1234.125, 0xc1cd27e440000004, 0xc1cd27e43ffffffc),
            (123456.75, 987654.5, 0x40fe240bffff7fee, 0x40fe240c00008012),
            (123456.75, 63113904000, 0x40fe240bffdfbffe, 0x40fe240c00204002)
        ]
        for (reference, target, previous, next) in cases {
            let date = Date(timeIntervalSinceReferenceDate: reference)
            let anchor = Date(timeIntervalSinceReferenceDate: target)
            let style = AnchoredRelativeFormatStyle(anchor: anchor)
            check(style.format(date) == "\(target.bitPattern):\(reference.bitPattern)", "anchor/reference order")
            check(style.input(before: date)?.timeIntervalSinceReferenceDate.bitPattern == previous, "anchored previous Date")
            check(style.input(after: date)?.timeIntervalSinceReferenceDate.bitPattern == next, "anchored next Date")
        }
        let empty = AnchoredRelativeFormatStyle(anchor: .distantFuture, allowedFields: [])
        let date = Date(timeIntervalSinceReferenceDate: 0)
        check(empty.format(date).isEmpty, "no fields, no display")
        check(empty.discreteInput(before: date) == nil, "no fields, no prior display change")
        check(empty.discreteInput(after: date) == nil, "no fields, no later display change")

        guard failures == 0 else { print("\(failures)/\(checks) failed"); exit(1) }
        print("PASS: \(checks) anchored and discrete Date checks (Linux, formatter spy)")
    }
}
