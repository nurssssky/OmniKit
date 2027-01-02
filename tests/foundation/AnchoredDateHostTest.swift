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

        // Exact endpoint goldens from Swift Foundation 6.2
        // DateRelativeFormatStyleTests.examples. Around the anchor these
        // comparisons use seconds; beyond 89 seconds, minutes. Removing
        // unrelated units preserves those boundaries for strict subsets.
        func adj(_ value: Date, down: Bool) -> Date {
            let t = value.timeIntervalSinceReferenceDate
            return Date(timeIntervalSinceReferenceDate: down ? t.nextDown : t.nextUp)
        }
        let seconds = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: [.second], calendar: utc)
        let minutes = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: [.minute], calendar: utc)
        let minuteSecond = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: [.minute, .second], calendar: utc)
        func at(_ seconds: Double) -> Date { noon.addingTimeInterval(seconds) }
        for (reference, before, after): (Double, Date, Date) in [
            (-1, at(-1.5), adj(at(-0.5), down: false)),
            (-0.5, at(-1.5), adj(at(-0.5), down: false)),
            (0, at(-0.5), at(0.5)),
            (0.5, adj(at(0.5), down: true), at(1.5)),
            (1, adj(at(0.5), down: true), at(1.5))
        ] {
            check(seconds.discreteInput(before: at(reference)) == before, "second bound below \(reference)")
            check(seconds.discreteInput(after: at(reference)) == after, "second bound above \(reference)")
        }
        for halfMinute in [89.5, 149.5, 209.5] {
            let negative = at(-halfMinute), positive = at(halfMinute)
            for style in [minutes, minuteSecond] {
                check(style.discreteInput(after: negative) == adj(negative, down: false), "next minute crossing")
                check(style.discreteInput(before: adj(negative, down: false)) == negative, "prior minute crossing")
                check(style.discreteInput(after: adj(positive, down: true)) == positive, "next elapsed minute crossing")
                check(style.discreteInput(before: positive) == adj(positive, down: true), "prior elapsed minute crossing")
            }
        }
        // Singleton minutes round across zero at ±29.5s, while mixed minute/
        // second selection crosses between one minute and 59 seconds.
        check(minutes.discreteInput(before: noon) == at(-29.5), "minute-only prior zero boundary")
        check(minutes.discreteInput(after: noon) == at(29.5), "minute-only next zero boundary")
        check(minuteSecond.discreteInput(after: at(-60)) == adj(at(-59.5), down: false), "minute to future seconds")
        check(minuteSecond.discreteInput(before: at(-59)) == at(-59.5), "future seconds to minute")
        check(minuteSecond.discreteInput(before: at(60)) == adj(at(59.5), down: true), "minute to elapsed seconds")
        check(minuteSecond.discreteInput(after: at(59)) == at(59.5), "elapsed seconds to minute")
        // The sparse year/second handoff in the upstream general algorithm
        // would jump nearly a year, skipping already-different outputs.
        // Unsupported field sets must retain their former behavior.
        for fields: Set<Field> in [[.year, .second], [.month, .week],
                                   [.year, .month, .week, .day, .hour, .minute, .second]] {
            let input = when(2020, 3, 1, using: utc)
            let style = AnchoredRelativeFormatStyle(anchor: when(2021, 3, 1, using: utc),
                                                   allowedFields: fields, calendar: utc)
            check(style.discreteInput(after: input) == input.addingTimeInterval(1), "fallback forward")
            check(style.discreteInput(before: input) == input.addingTimeInterval(-1), "fallback backward")
        }
        let hour = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: [.hour], calendar: utc)
        check(hour.discreteInput(after: noon) == at(1799.5), "hour zero upper tie")
        check(hour.discreteInput(before: noon) == at(-1799.5), "hour zero lower tie")
        for fields: Set<Field> in [[.hour, .minute], [.hour, .minute, .second]] {
            let style = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: fields, calendar: utc)
            check(style.discreteInput(before: at(3600)) == adj(at(3569.5), down: true), "hour breaks into minutes")
            check(style.discreteInput(after: at(-3600)) == adj(at(-3569.5), down: false), "hour breaks into future minutes")
        }
        // Hours/seconds has a genuine 3,600-to-one handoff: with no
        // minutes to promote, 3,599 s stays seconds; the first hour starts
        // at 3,599.5 s. From there hours round at half-hour intervals.
        // Check the *first representable changed Date* and its immediately
        // adjacent unchanged neighbor in each direction, even across a
        // non-hour DST offset change. The formatter spy observes real
        // Calendar component selection, not localized strings.
        var lordHowe = utc
        lordHowe.timeZone = TimeZone(identifier: "Australia/Lord_Howe")!
        for (target, cal, label): (Date, Calendar, String) in [
            (noon.addingTimeInterval(0.125), utc, "UTC fractional anchor"),
            (when(2021, 3, 14, 3, using: pacific), pacific, "US spring"),
            (when(2021, 11, 7, 3, using: pacific), pacific, "US fall"),
            (when(2021, 10, 3, 3, using: lordHowe), lordHowe, "30-minute spring"),
            (when(2021, 4, 4, 3, using: lordHowe), lordHowe, "30-minute fall")
        ] {
            let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: [.hour, .second], calendar: cal)
            for sign in [-1, 1] {
                func offset(_ seconds: Double) -> Date { target.addingTimeInterval(Double(sign) * seconds) }
                for (elapsed, nearTie, farTie, unit, value): (Double, Double, Double, String, Int) in [
                    (1, 0.5, 1.5, "second", 1), (2500, 2499.5, 2500.5, "second", 2500),
                    (3599, 3598.5, 3599.5, "second", 3599), (3600, 3599.5, 5399.5, "hour", 1),
                    (5399, 3599.5, 5399.5, "hour", 1), (5400, 5399.5, 8999.5, "hour", 2),
                    (9000, 8999.5, 12599.5, "hour", 3)
                ] {
                    let input = offset(elapsed)
                    let expected = "\(unit):\(-sign * value)"
                    let near = adj(offset(nearTie), down: sign > 0)
                    let far = offset(farTie)
                    let before = sign > 0 ? near : far, after = sign > 0 ? far : near
                    let details = "\(label) \(sign)×\(elapsed)"
                    check(style.format(input) == expected, "hour/second value " + details)
                    check(style.discreteInput(before: input) == before, "hour/second prior boundary " + details)
                    check(style.discreteInput(after: input) == after, "hour/second next boundary " + details)
                    check(style.format(before) != expected && style.format(adj(before, down: false)) == expected,
                          "hour/second prior neighbors " + details)
                    check(style.format(after) != expected && style.format(adj(after, down: true)) == expected,
                          "hour/second next neighbors " + details)
                }
            }
        }
        // A displayed zero can be entered from either side of the
        // anchor. Neither outer boundary counts toward zero, even when
        // getting there crosses the anchor. The old rounding path added
        // a second to the opposite outer boundary.
        for (fields, tie): (Set<Field>, Double) in [
            ([.hour], 1799.5), ([.minute], 29.5),
            ([.day, .hour], 1799.5)
        ] {
            let style = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: fields, calendar: utc)
            let lower = at(-tie), upper = at(tie)
            for input in [adj(lower, down: false), noon, adj(upper, down: true)] {
                check(style.discreteInput(before: input) == lower, "zero's lower boundary independent of input side")
                check(style.discreteInput(after: input) == upper, "zero's upper boundary independent of input side")
                check(style.format(adj(lower, down: false)) == style.format(input)
                      && style.format(adj(upper, down: true)) == style.format(input),
                      "zero's adjacent interior outputs")
            }
        }

        // Hour/day handoff goldens. For a full 23/24/25 elapsed-hour
        // civil day the rounded hour can promote half an hour early.
        // A 23.5h or 24.5h day is not an integer multiple of an hour.
        // In the fall overlap the first 01:45 and second 01:45 are
        // distinct instants; in the spring gap, 02:45 the previous
        // day can encounter a missing wall-clock counterpart.
        // Expected elapsed thresholds are given in seconds before the
        // half-second anchor-relative reference rounding adjustment.
        let firstFall = when(2021, 11, 7, 8, 45, using: utc)
        let secondFall = when(2021, 11, 7, 9, 45, using: utc)
        let springGap = when(2021, 3, 13, 2, 45, using: pacific)
        let springFirst = when(2021, 3, 14, 3, using: pacific)
        let dayHourCases: [(Date, Calendar, String, Double, Int, Double, Int)] = [
            (noon.addingTimeInterval(0.125), utc, "UTC fractional", 84600, 23, 84600, 23),
            (dstEnd, pacific, "spring 23h past", 81000, 22, 84600, 23),
            (dstStart, pacific, "spring 23h future", 84600, 23, 81000, 22),
            (fallEnd, pacific, "fall 25h past", 88200, 24, 84600, 23),
            (fallStart, pacific, "fall 25h future", 84600, 23, 88200, 24),
            (when(2021, 10, 2, using: lordHowe), lordHowe, "30-minute spring", 84600, 23, 84600, 23),
            (when(2021, 4, 3, using: lordHowe), lordHowe, "30-minute fall", 84600, 23, 88200, 24),
            (firstFall, pacific, "first repeated 01:45", 84600, 23, 87300, 24),
            (secondFall, pacific, "second repeated 01:45", 88200, 24, 84600, 23),
            (springGap, pacific, "nonexistent next-day counterpart", 84600, 23, 83700, 23),
            (springFirst, pacific, "first post-gap instant", 81000, 22, 81000, 22)
        ]
        for (target, cal, label, past, lastPastHour, future, lastFutureHour) in dayHourCases {
            let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: [.day, .hour], calendar: cal)
            for (sign, threshold, lastHour) in [(-1, past, lastPastHour), (1, future, lastFutureHour)] {
                let tie = target.addingTimeInterval(Double(sign) * (threshold - 0.5))
                let inside = adj(tie, down: sign > 0)
                let detail = "day/hour \(label) direction \(sign)"
                check(style.format(tie) == "day:\(-sign)", detail + " first day")
                check(style.format(inside) == "hour:\(-sign * lastHour)", detail + " last hour")
                let fromHour = sign > 0 ? style.discreteInput(after: inside) : style.discreteInput(before: inside)
                let fromDay = sign > 0 ? style.discreteInput(before: tie) : style.discreteInput(after: tie)
                check(fromHour == tie, detail + " hour to day")
                check(fromDay == inside, detail + " day to hour")
            }

            // Sweep a closed six-day window. Independently bracket every
            // component transition by sampling at 10-minute intervals,
            // then narrow that local bracket to adjacent representable
            // Date values. Validate both directions from the first/last
            // and middle of each complete constant-output interval.
            // This oracle uses the formatter spy's selected components,
            // never a value returned by discreteInput.
            let start = target.addingTimeInterval(-3 * 86400)
            let end = target.addingTimeInterval(3 * 86400)
            var changes: [(date: Date, output: String)] = [(start, style.format(start))]
            var lastSample = start
            while lastSample < end {
                let sample = lastSample.addingTimeInterval(600)
                let output = style.format(sample)
                if output != changes.last!.output {
                    var lo = lastSample.timeIntervalSinceReferenceDate
                    var hi = sample.timeIntervalSinceReferenceDate
                    while lo.nextUp < hi {
                        let mid = lo + (hi - lo) * 0.5
                        if mid == lo || mid == hi { break }
                        if style.format(Date(timeIntervalSinceReferenceDate: mid)) == changes.last!.output {
                            lo = mid
                        } else {
                            hi = mid
                        }
                    }
                    changes.append((Date(timeIntervalSinceReferenceDate: hi), output))
                }
                lastSample = sample
            }
            check(changes.count >= 50, label + " complete day/hour sweep")
            for index in 1..<(changes.count - 1) {
                let lower = changes[index].date
                let upper = changes[index + 1].date
                let before = adj(lower, down: true)
                let last = adj(upper, down: true)
                for sample in [lower, last, lower.addingTimeInterval(upper.timeIntervalSince(lower) * 0.5)] {
                    check(style.discreteInput(before: sample) == before, label + " sweep previous neighbor")
                    check(style.discreteInput(after: sample) == upper, label + " sweep next neighbor")
                }
            }
        }

        // Day with any other nonempty selection of subday fields. The
        // previous fallback stepped a second even when an unchanged minute,
        // hour, or civil day spanned that point. Independently search each
        // local output interval with fixed, small steps and arithmetic
        // bisection, not the implementation's boundary candidate or bit
        // search. This also detects skipped labels at sparse handoffs.
        let mixedDayFields: [Set<Field>] = [
            [.day, .minute], [.day, .second], [.day, .hour, .minute],
            [.day, .hour, .second], [.day, .minute, .second],
            [.day, .hour, .minute, .second]
        ]
        func observedBoundary(_ style: AnchoredRelativeFormatStyle, _ input: Date,
                              down: Bool) -> Date? {
            let output = style.format(input)
            let step: Double
            if output.hasPrefix("day:") { step = 900 }
            else if output.hasPrefix("hour:") { step = 300 }
            else if output.hasPrefix("minute:") { step = 5 }
            else { step = 0.125 }
            var inside = input.timeIntervalSinceReferenceDate
            for _ in 0..<400 {
                var outside = inside + (down ? -step : step)
                let candidate = Date(timeIntervalSinceReferenceDate: outside)
                if style.format(candidate) == output {
                    inside = outside
                    continue
                }
                // Refine from adjacent fixed-step samples in real Date
                // arithmetic, including representable values near zero.
                while (down ? outside.nextUp < inside : inside.nextUp < outside) {
                    let mid = inside + (outside - inside) * 0.5
                    if mid == inside || mid == outside { break }
                    if style.format(Date(timeIntervalSinceReferenceDate: mid)) == output {
                        inside = mid
                    } else {
                        outside = mid
                    }
                }
                return Date(timeIntervalSinceReferenceDate: outside)
            }
            return nil
        }

        for (target, cal, label, _, _, _, _) in dayHourCases {
            for fields in mixedDayFields {
                let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: fields, calendar: cal)
                // Include true civil-day handoffs on both sides, plus
                // fractional ties and sparse hour/second thresholds.
                var offsets: Set<Double> = [0, -0.5, 0.5, -0.25, 0.25, -29.5, 29.5,
                    -59.5, 59.5, -3569.5, 3569.5, -3599.5, 3599.5,
                    -5399.5, 5399.5, -172800, 172800, -259200, 259200]
                for sign in [-1, 1] {
                    let civil = cal.date(byAdding: .day, value: sign, to: target)!
                    let elapsed = civil.timeIntervalSince(target)
                    for shift in [-3600.0, -1800, -1799.5, -60, -30, -29.5, -1, -0.5, 0, 0.5,
                                  1, 29.5, 30, 60, 1799.5, 1800, 3600] {
                        offsets.insert(elapsed + shift)
                    }
                }
                for offset in offsets.sorted() {
                    let input = target.addingTimeInterval(offset)
                    let output = style.format(input)
                    for down in [false, true] {
                        let expect = observedBoundary(style, input, down: down)
                        let actual = down ? style.discreteInput(before: input) : style.discreteInput(after: input)
                        let detail = "mixed day \(label) \(fields) offset=\(offset) down=\(down)"
                        check(expect != nil && actual == expect, detail + " first changed Date")
                        if let actual {
                            check((down ? actual < input : actual > input)
                                  && style.format(actual) != output
                                  && style.format(adj(actual, down: !down)) == output,
                                  detail + " exact adjacent output")
                        }
                    }
                }
            }
        }

        // Whole-day offset jump and a non-Gregorian calendar also use
        // actual civil-day intervals rather than a fixed 86,400s ratio.
        var apia = utc
        apia.timeZone = TimeZone(identifier: "Pacific/Apia")!
        var hebrew = Calendar(identifier: .hebrew)
        hebrew.timeZone = pacific.timeZone
        for (target, cal) in [(when(2011, 12, 29, using: apia), apia),
                              (when(2011, 12, 31, using: apia), apia),
                              (dstEnd, hebrew)] {
            for fields in mixedDayFields {
                let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: fields, calendar: cal)
                for offset in [-172800.0, -86400, -86399.5, -84600, -60, 0, 60, 84600, 86399.5, 86400, 172800] {
                    let input = target.addingTimeInterval(offset)
                    for down in [false, true] {
                        let expect = observedBoundary(style, input, down: down)
                        let actual = down ? style.discreteInput(before: input) : style.discreteInput(after: input)
                        check(expect != nil && actual == expect, "mixed day whole-day jump/alternate calendar")
                    }
                }
            }
        }

        for fields in mixedDayFields {
            // Fixed UTC day/minute and day/second handoff goldens, rather
            // than merely agreeing with the selected-component spy.
            if fields == [.day, .minute] || fields == [.day, .second] {
                let style = AnchoredRelativeFormatStyle(anchor: noon, allowedFields: fields, calendar: utc)
                let isMinute = fields.contains(.minute)
                let elapsed = isMinute ? 86369.5 : 86399.5
                let value = isMinute ? 1439 : 86399
                let name = isMinute ? "minute" : "second"
                for sign in [-1, 1] {
                    let tie = at(Double(sign) * elapsed)
                    let inside = adj(tie, down: sign > 0)
                    check(style.format(tie) == "day:\(-sign)", "mixed day fixed first day")
                    check(style.format(inside) == "\(name):\(-sign * value)", "mixed day fixed last subday")
                    check((sign > 0 ? style.discreteInput(after: inside) : style.discreteInput(before: inside)) == tie,
                          "mixed day fixed outward handoff")
                    check((sign > 0 ? style.discreteInput(before: tie) : style.discreteInput(after: tie)) == inside,
                          "mixed day fixed inward handoff")
                }
            }
            for target in [Date(timeIntervalSinceReferenceDate: -29.5),
                           Date(timeIntervalSinceReferenceDate: 29.5),
                           Date.distantPast.addingTimeInterval(2 * 86400),
                           Date.distantFuture.addingTimeInterval(-2 * 86400)] {
                let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: fields, calendar: utc)
                for offset in [-86400.0, -1800, 0, 1800, 86400] {
                    let input = target.addingTimeInterval(offset)
                    for down in [false, true] {
                        let expected = observedBoundary(style, input, down: down)
                        let actual = down ? style.discreteInput(before: input) : style.discreteInput(after: input)
                        check(expected != nil && actual == expected, "mixed day finite/epoch boundary")
                    }
                }
            }
        }

        // Near Date's reference epoch, a difference from an offset
        // anchor can round away many representable near-zero values.
        // On both sides, refine without a time epsilon or pathological
        // arithmetic-midpoint iterations through subnormal values.
        for anchorSeconds in [-1799.5, 1799.5] {
            let target = Date(timeIntervalSinceReferenceDate: anchorSeconds)
            let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: [.day, .hour], calendar: utc)
            let movingDown = anchorSeconds > 0
            let bound = movingDown ? style.discreteInput(before: target) : style.discreteInput(after: target)
            if let bound = bound {
                check(abs(bound.timeIntervalSinceReferenceDate) < 1e-9, "epoch-near boundary")
                check(style.format(bound) != style.format(target), "epoch-near changed value")
                check(style.format(adj(bound, down: !movingDown)) == style.format(target), "epoch-near unchanged neighbor")
            } else {
                check(false, "epoch-near boundary exists")
            }
        }
        // Foundation's documented distant dates are still finite. A
        // bracket must terminate in both directions when its values are
        // large (and Calendar still provides distinct components).
        for target in [Date.distantPast.addingTimeInterval(2 * 86400),
                       Date.distantFuture.addingTimeInterval(-2 * 86400)] {
            let style = AnchoredRelativeFormatStyle(anchor: target, allowedFields: [.day, .hour], calendar: utc)
            for offset in [-86400.0, -1800, 0, 1800, 86400] {
                let input = target.addingTimeInterval(offset)
                for movingDown in [false, true] {
                    let bound = movingDown ? style.discreteInput(before: input) : style.discreteInput(after: input)
                    if let bound = bound {
                        check(bound.timeIntervalSinceReferenceDate.isFinite && (movingDown ? bound < input : bound > input),
                              "distant finite boundary progresses")
                        check(style.format(bound) != style.format(input), "distant changed value")
                        check(style.format(adj(bound, down: !movingDown)) == style.format(input), "distant unchanged neighbor")
                    } else { check(false, "distant finite boundary exists") }
                }
            }
        }

        // Fixed civil boundaries for the singleton year, month and week.
        var monday = utc
        monday.firstWeekday = 2
        monday.minimumDaysInFirstWeek = 4
        for (unit, anchor, input, start, end): (Field, Date, Date, Date, Date) in [
            (.year, noon, when(2019, 11, 20, using: monday), when(2019, 1, 1, 0, using: monday),
             when(2020, 1, 1, 0, using: monday)),
            (.month, noon, when(2021, 4, 20, using: monday), when(2021, 4, 1, 0, using: monday),
             when(2021, 5, 1, 0, using: monday)),
            (.week, when(2021, 1, 13, using: monday), when(2021, 1, 6, using: monday),
             when(2021, 1, 4, 0, using: monday), when(2021, 1, 11, 0, using: monday))
        ] {
            let style = AnchoredRelativeFormatStyle(anchor: anchor, allowedFields: [unit], calendar: monday)
            let lower = style.discreteInput(before: input), upper = style.discreteInput(after: input)
            check(lower.map { abs($0.timeIntervalSince(start)) <= 0.50001 } == true, "previous civil boundary")
            check(upper.map { abs($0.timeIntervalSince(end)) <= 0.50001 } == true, "next civil boundary")
            check(lower.map { style.format($0.addingTimeInterval(-0.01)) != style.format(input) } == true,
                  "lower civil boundary crosses a selected value")
            check(upper.map { style.format($0.addingTimeInterval(0.01)) != style.format(input) } == true,
                  "upper civil boundary crosses a selected value")
        }
        // Direction checks from Swift Foundation's published regression dates.
        func forward(_ fields: Set<Field>, _ target: Double, _ input: Double, down: Bool) {
            let style = AnchoredRelativeFormatStyle(anchor: Date(timeIntervalSinceReferenceDate: target),
                allowedFields: fields, calendar: utc)
            let date = Date(timeIntervalSinceReferenceDate: input)
            let bound = down ? style.discreteInput(before: date) : style.discreteInput(after: date)
            check(bound.map { down ? $0 < date : $0 > date } == true, "far date progresses")
        }
        forward([.minute], 724685580.417914, 12176601839.415668, down: false)
        forward([.minute], 724686086.706003, -24141834543.08099, down: true)
        forward([.minute, .second], 724688507.315708, 6013270816.926929, down: false)
        // Verify a complete week of non-localized component transitions in both
        // directions. The expected civil-midnight crossings are computed from
        // independent Gregorian day starts, not from discreteBoundary.
        func checkDays(anchor: Date, in calendar: Calendar, label: String) {
            let style = AnchoredRelativeFormatStyle(anchor: anchor, allowedFields: [.day], calendar: calendar)
            for offset in -3...3 {
                let input = calendar.date(byAdding: .day, value: offset, to: anchor)!
                let start = calendar.startOfDay(for: input)
                let end = calendar.date(byAdding: .day, value: 1, to: start)!
                guard let earlier = style.discreteInput(before: input),
                      let later = style.discreteInput(after: input) else {
                    check(false, "\(label) missing day boundary")
                    continue
                }
                check(abs(earlier.timeIntervalSince(start)) <= 0.50001, "\(label) previous local midnight")
                check(abs(later.timeIntervalSince(end)) <= 0.50001, "\(label) next local midnight")
                check(style.format(earlier.addingTimeInterval(-0.01)) == "day:\(1-offset)", "\(label) before lower bound")
                check(style.format(earlier.addingTimeInterval(0.01)) == "day:\(-offset)", "\(label) after lower bound")
                check(style.format(later.addingTimeInterval(-0.01)) == "day:\(-offset)", "\(label) before upper bound")
                check(style.format(later.addingTimeInterval(0.01)) == "day:\(-1-offset)", "\(label) after upper bound")
            }
        }
        checkDays(anchor: noon, in: utc, label: "ordinary week")
        checkDays(anchor: dstEnd, in: pacific, label: "spring transition")
        checkDays(anchor: fallEnd, in: pacific, label: "fall transition")

        guard failures == 0 else { print("\(failures)/\(checks) failed"); exit(1) }
        print("PASS: \(checks) anchored and discrete Date checks (Linux, formatter spy)")
    }
}
