// Swift 5.8 corelibs has Date but not Darwin's formatting overlay. The
// formatter spy records dates or the selected component, not ICU output.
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
    func localizedString(from components: DateComponents) -> String {
        let fields: [(String, Int?)] = [
            ("year", components.year), ("month", components.month), ("week", components.weekOfMonth),
            ("day", components.day), ("hour", components.hour), ("minute", components.minute),
            ("second", components.second), ("nanosecond", components.nanosecond)
        ]
        return fields.compactMap { name, value in
            value.map { "\(name):\($0)" }
        }.joined(separator: ",")
    }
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

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        func when(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12,
                  _ minute: Int = 0, _ second: Int = 0, using calendar: Calendar) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day,
                                               hour: hour, minute: minute, second: second))!
        }
        let noon = when(2021, 6, 10, using: utc)
        typealias Field = AnchoredRelativeFormatStyle.Field
        func field(_ allowed: Set<Field>, _ target: Date, _ reference: Date,
                   _ expected: String, _ calendar: Calendar) {
            for presentation: AnchoredRelativeFormatStyle.Presentation in [.named, .numeric] {
                let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: allowed,
                    presentation: presentation, locale: Locale(identifier: "en_US"), calendar: calendar)
                let actual = style.format(reference)
                check(actual == expected, "fields \(allowed) expected \(expected), got \(actual)")
            }
        }
        // Fixed component/value goldens from the public Swift Foundation 6.2
        // DateRelativeFormatStyleTests.testAllowedFieldsNamed/Numeric. These
        // exercise real Calendar math; the spy does not produce localized text.
        field([.year], noon, noon, "year:0", utc)
        field([.year], when(2020, 12, 6, using: utc), when(2021, 1, 10, using: utc), "year:-1", utc)
        field([.year, .hour], when(2021, 6, 11, using: utc), when(2021, 6, 1, using: utc), "hour:240", utc)
        field([.year, .hour], when(2020, 12, 6, using: utc), when(2021, 1, 10, using: utc), "hour:-840", utc)
        field([.year, .hour], when(2020, 1, 10, using: utc), when(2021, 1, 10, using: utc), "year:-1", utc)
        field([.minute], noon.addingTimeInterval(-29), noon, "minute:0", utc)
        field([.minute], noon.addingTimeInterval(-30), noon, "minute:-1", utc)
        field([.minute], noon.addingTimeInterval(-60), noon, "minute:-1", utc)
        field([.hour], noon.addingTimeInterval(-600), noon, "hour:0", utc)
        field([.hour, .minute], noon.addingTimeInterval(-630), noon, "minute:-11", utc)
        field([.day], when(2021, 6, 8, 13, using: utc), noon, "day:-2", utc)
        field([.day], when(2021, 6, 9, 13, using: utc), noon, "day:-1", utc)
        field([.day], when(2021, 6, 11, 7, using: utc), noon, "day:1", utc)
        // Owner cases: rollover, half-second ties, week, DST and a leap day.
        field([.second], noon.addingTimeInterval(-0.5), noon, "second:-1", utc)
        field([.second], noon.addingTimeInterval(0.5), noon, "second:1", utc)
        field([.minute, .second], noon.addingTimeInterval(59.5), noon, "minute:1", utc)
        field([.minute, .hour], noon.addingTimeInterval(3599.5), noon, "hour:1", utc)
        field([.minute], noon.addingTimeInterval(7200), noon, "minute:120", utc)
        field([.week], noon.addingTimeInterval(14 * 86400), noon, "week:2", utc)
        field([.month], when(2021, 6, 1, using: utc), when(2021, 5, 31, using: utc), "month:1", utc)
        field([.day], when(2024, 3, 1, using: utc), when(2024, 2, 28, using: utc), "day:2", utc)
        var pacific = utc
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let dstStart = when(2021, 3, 13, using: pacific)
        let dstEnd = when(2021, 3, 14, using: pacific)
        field([.day], dstEnd, dstStart, "day:1", pacific)
        field([.hour], dstEnd, dstStart, "hour:23", pacific)
        let fallStart = when(2021, 11, 6, using: pacific)
        let fallEnd = when(2021, 11, 7, using: pacific)
        field([.day], fallEnd, fallStart, "day:1", pacific)
        field([.hour], fallEnd, fallStart, "hour:25", pacific)

        guard failures == 0 else { print("\(failures)/\(checks) failed"); exit(1) }
        print("PASS: \(checks) anchored and discrete Date checks (Linux, formatter spy)")
    }
}
