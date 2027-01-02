import Foundation

public struct AnchoredRelativeFormatStyle: DiscreteFormatStyle, Codable, Hashable, Sendable {
    public typealias FormatInput = Date
    public typealias FormatOutput = String
    public typealias Presentation = Date.RelativeFormatStyle.Presentation
    public typealias UnitsStyle = Date.RelativeFormatStyle.UnitsStyle
    public typealias Field = Date.ComponentsFormatStyle.Field

    public var anchor: Date
    public var allowedFields: Set<Field>
    public var presentation: Presentation
    public var unitsStyle: UnitsStyle
    public var locale: Locale
    public var calendar: Calendar
    public var capitalizationContext: FormatStyleCapitalizationContext

    private static let allFields: Set<Field> = [.year, .month, .week, .day, .hour, .minute, .second]

    public init(
        anchor: Date,
        presentation: Presentation = .numeric,
        unitsStyle: UnitsStyle = .wide,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        capitalizationContext: FormatStyleCapitalizationContext = .unknown
    ) {
        self.anchor = anchor
        self.allowedFields = Self.allFields
        self.presentation = presentation
        self.unitsStyle = unitsStyle
        self.locale = locale
        self.calendar = calendar
        self.capitalizationContext = capitalizationContext
    }

    public init(
        anchor: Date,
        allowedFields: Set<Field>,
        presentation: Presentation = .numeric,
        unitsStyle: UnitsStyle = .wide,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        capitalizationContext: FormatStyleCapitalizationContext = .unknown
    ) {
        self.anchor = anchor
        self.allowedFields = allowedFields
        self.presentation = presentation
        self.unitsStyle = unitsStyle
        self.locale = locale
        self.calendar = calendar
        self.capitalizationContext = capitalizationContext
    }

    public func locale(_ locale: Locale) -> AnchoredRelativeFormatStyle {
        var copy = self
        copy.locale = locale
        return copy
    }

    public func format(_ input: Date) -> String {
        guard !allowedFields.isEmpty else { return "" }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.unitsStyle = Self.mapUnitsStyle(unitsStyle)
        formatter.dateTimeStyle = presentation == .named ? .named : .numeric
        formatter.formattingContext = Self.mapFormattingContext(capitalizationContext)
        if allowedFields == Self.allFields {
            return formatter.localizedString(for: anchor, relativeTo: input)
        }
        guard let (component, value) = restrictedComponent(relativeTo: input) else { return "" }
        var components = DateComponents()
        components.setValue(value, for: component)
        return formatter.localizedString(from: components)
    }

    // Selection adapted from swift-foundation swift-6.2-RELEASE,
    // Date+RelativeFormatStyle.swift and ICURelativeDateFormatter.swift.
    // Copyright (c) 2020 Apple Inc. and the Swift project authors.
    // Apache 2.0 with Runtime Library Exception; see LICENSE.md.
    // Typed accessors return nil for an unset field on legacy Foundation;
    // value(for:) on Swift 5.8 corelibs can return NSDateComponentUndefined.
    private static let orderedFields: [(Field, Calendar.Component, KeyPath<DateComponents, Int?>)] = [
        (.year, .year, \.year), (.month, .month, \.month), (.week, .weekOfMonth, \.weekOfMonth),
        (.day, .day, \.day), (.hour, .hour, \.hour), (.minute, .minute, \.minute),
        (.second, .second, \.second)
    ]

    private typealias ComponentValue = (component: Calendar.Component, value: Int)

    private static func firstNonZero(in components: DateComponents) -> ComponentValue? {
        for (_, unit, key) in orderedFields {
            if let value = components[keyPath: key], value != 0 { return (unit, value) }
        }
        return nil
    }

    private func restrictedComponent(relativeTo input: Date) -> ComponentValue? {
        let allowed = Self.orderedFields.compactMap { allowedFields.contains($0.0) ? $0.1 : nil }
        guard let smallest = allowed.last else { return nil }
        let reference = anchor.addingTimeInterval(input.timeIntervalSince(anchor).rounded(.toNearestOrAwayFromZero))
        let units = Set(allowed)
        let difference = calendar.dateComponents(units, from: reference, to: anchor)
        let first = Self.firstNonZero(in: difference) ?? (component: smallest, value: 0)

        switch first.component {
        case .hour, .minute, .second:
            return roundedSubday(first, reference: reference, allowed: units) ?? first
        default:
            // Count crossed calendar units rather than full elapsed 24h days,
            // fixed-length months, etc. Align the reference in its own calendar.
            guard let interval = calendar.dateInterval(of: first.component, for: reference) else { return first }
            let boundary = reference < anchor ? interval.start : interval.start.addingTimeInterval(interval.duration - 1)
            return Self.firstNonZero(in: calendar.dateComponents(units, from: boundary, to: anchor)) ?? first
        }
    }

    private func roundedSubday(_ first: ComponentValue, reference: Date,
                               allowed: Set<Calendar.Component>) -> ComponentValue? {
        let ordered = Self.orderedFields.map { $0.1 }
        guard let firstIndex = ordered.firstIndex(of: first.component) else { return nil }
        // Include omitted smaller units for rounding, but never display them.
        let workingUnits = Set(ordered[firstIndex...]).union([.nanosecond])
        var parts = calendar.dateComponents(workingUnits, from: reference, to: anchor)
        guard let nanos = parts.nanosecond else { return nil }
        if let seconds = parts.second, abs(nanos) >= 500_000_000 {
            parts.second = seconds + nanos.signum()
        }
        let nonzero = Self.firstNonZero(in: parts).flatMap { ordered.firstIndex(of: $0.component) }
        // Nearest allowed unit at least as large as the largest nonzero part.
        guard let index = ordered.indices.last(where: { allowed.contains(ordered[$0]) && $0 <= (nonzero ?? ordered.count) })
        else { return nil }
        let unit = ordered[index]
        let smaller: Calendar.Component = index + 1 < ordered.count ? ordered[index + 1] : .nanosecond
        let remainder = index + 1 < ordered.count ? (parts[keyPath: Self.orderedFields[index + 1].2] ?? 0) : nanos
        var value = parts[keyPath: Self.orderedFields[index].2] ?? 0
        if let span = calendar.range(of: smaller, in: unit, for: anchor), abs(remainder) * 2 >= span.count {
            value += remainder > 0 ? 1 : -1
        }
        // Rounding can promote 60 minutes to 1 hour, but only when hour is
        // itself allowed. Keep the precise first computation absent promotion.
        guard let shifted = calendar.date(byAdding: unit, value: -value, to: anchor) else { return nil }
        if let promoted = Self.firstNonZero(in: calendar.dateComponents(allowed, from: shifted, to: anchor)),
           promoted.component != unit {
            return promoted
        }
        return (unit, value)
    }

    // Calendar-boundary logic adapted from the Swift Foundation 6.2
    // Date+AnchoredRelativeFormatStyle.swift DiscreteFormatStyle conformance.
    // Copyright (c) 2023 Apple Inc. and the Swift project authors.
    // Apache 2.0 with Runtime Library Exception; see LICENSE.md.
    private func discreteBoundary(for input: Date, movingDown: Bool) -> Date? {
        guard !allowedFields.isEmpty else { return nil }
        // A sparse field handoff cannot use range(of:in:).count as
        // a conversion ratio (e.g. seconds in a year reports only 60).
        // Keep the former one-second fallback outside proven field sets.
        let mixedDay = allowedFields.count > 1 && allowedFields.contains(.day)
            && allowedFields.isSubset(of: [.day, .hour, .minute, .second])
        let supported = allowedFields.count == 1
            || allowedFields.isSubset(of: [.hour, .minute, .second])
            || mixedDay
        guard supported else { return input.addingTimeInterval(movingDown ? -1 : 1) }

        guard let current = restrictedComponent(relativeTo: input),
              let currentIndex = Self.orderedFields.firstIndex(where: { $0.1 == current.component }) else { return nil }
        if mixedDay && allowedFields != [.day, .hour] {
            return mixedDayBoundary(for: input, movingDown: movingDown, current: current)
        }
        // A zero label spans the anchor; both of its outer bounds round
        // away from zero regardless of the starting input's side.
        let towardZero = current.value != 0 && (movingDown ? input > anchor : input < anchor)
        let fields = Self.orderedFields
        var index = currentIndex
        if towardZero && (current.value == 1 || current.value == -1),
           let smaller = fields.indices.first(where: { $0 > currentIndex && allowedFields.contains(fields[$0].0) }) {
            index = smaller
        }
        let unit = fields[index].1
        let alignedUnit = unit != .hour && unit != .minute && unit != .second
        var largest = current
        if current.component == .hour && unit == .second {
            // With minutes excluded, the last seconds label before +/-1h
            // is 3,599, not 59. Calendar.range(of: .second, in: .hour)
            // describes second-of-minute values (0..<60), not the elapsed
            // seconds in an hour. Foundation's subday hours are 3,600s,
            // including across offset transitions.
            largest = (.second, current.value * 3600)
        } else if index != currentIndex,
           let range = calendar.range(of: unit, in: current.component, for: anchor),
           let edge = calendar.date(byAdding: current.component, value: movingDown ? 1 : -1, to: anchor) {
            let maximum = range.count + 1
            var selected = range.count
            for count in stride(from: maximum, through: 0, by: -1) {
                guard let date = calendar.date(byAdding: unit, value: -current.value * count, to: anchor),
                      movingDown ? date <= edge : (date >= edge && date > input) else { continue }
                selected = count < maximum && !movingDown && date > edge ? count + 1 : count
                break
            }
            largest = (unit, current.value * selected)
        }
        guard var bound = calendar.date(byAdding: largest.component, value: -largest.value, to: anchor) else { return nil }
        if alignedUnit {
            guard let interval = calendar.dateInterval(of: largest.component, for: bound) else { return nil }
            let nanos = calendar.component(.nanosecond, from: anchor)
            bound = movingDown ? interval.start : interval.start.addingTimeInterval(interval.duration.nextDown)
            bound = bound.addingTimeInterval(1e-9 * Double(movingDown ? nanos : nanos - 1_000_000_000))
        }
        let rounding: [Calendar.Component] = !alignedUnit && index + 1 < fields.count
            ? [fields[index + 1].1, .nanosecond] : [.nanosecond]
        let direction = movingDown ? -1 : 1
        func adjacent(_ date: Date) -> Date {
            let seconds = date.timeIntervalSinceReferenceDate
            return Date(timeIntervalSinceReferenceDate: movingDown ? seconds.nextDown : seconds.nextUp)
        }
        for roundingUnit in rounding {
            let sign = roundingUnit == .nanosecond && rounding.count > 1 ? (towardZero == movingDown ? -1 : 1) : direction
            guard let span = calendar.range(of: roundingUnit, in: largest.component, for: anchor),
                  let rounded = calendar.date(byAdding: roundingUnit, value: sign * span.count / 2, to: bound) else {
                return adjacent(bound)
            }
            bound = rounded
        }
        let candidate = towardZero && ((input < anchor) == (bound < anchor)) ? adjacent(bound) : bound
        if allowedFields == [.day, .hour] {
            return refineDayHourBoundary(for: input, movingDown: movingDown, current: current, candidate: candidate)
        }
        return candidate
    }

    private func refineDayHourBoundary(for input: Date, movingDown: Bool, current: ComponentValue, candidate: Date) -> Date? {
        func isCurrent(_ date: Date) -> Bool {
            guard let selected = restrictedComponent(relativeTo: date) else { return false }
            return selected.component == current.component && selected.value == current.value
        }
        // The Calendar-derived bound is correct whenever its immediate
        // neighbor on the input side still selects the current component.
        let candidateValue = candidate.timeIntervalSinceReferenceDate
        guard candidateValue.isFinite, input.timeIntervalSinceReferenceDate.isFinite else { return nil }
        let inward = Date(timeIntervalSinceReferenceDate: movingDown ? candidateValue.nextUp : candidateValue.nextDown)
        if (movingDown ? candidate < input : candidate > input), !isCurrent(candidate), isCurrent(inward) {
            return candidate
        }

        // A 23/25-hour (or fractional-hour) civil day or ambiguous local
        // time may make adding one day to the anchor differ from counting a
        // day backward from the input. The mixed day/hour selector can
        // first display a day before or after rounding to a whole hour.
        // On this handoff, the anchor is a known distinct hour:0.
        let edge: Date
        if current.component == .day && (current.value == 1 || current.value == -1)
            && (movingDown ? input > anchor : input < anchor) {
            edge = anchor
        } else if (movingDown ? candidate < input : candidate > input),
                  !isCurrent(candidate) {
            // Within an hour interval, a day promotion can precede
            // the predicted half-hour boundary.
            edge = candidate
        } else {
            // Exactly represented calendar bounds can differ by one
            // conversion step. Probe beyond the candidate within one
            // integer-second rounding interval.
            let farther = candidate.addingTimeInterval(movingDown ? -1 : 1)
            guard (movingDown ? farther < input : farther > input), !isCurrent(farther) else {
                // Calendar may not supply a usable ordered bracket at
                // its representational limits. Retain the conservative
                // stepping behavior rather than claiming an exact bound.
                let fallback = input.addingTimeInterval(movingDown ? -1 : 1)
                return (movingDown ? fallback < input : fallback > input) ? fallback : nil
            }
            edge = farther
        }
        return refineChangedBoundary(for: input, movingDown: movingDown, edge: edge, isCurrent: isCurrent)
    }

    private func mixedDayBoundary(for input: Date, movingDown: Bool, current: ComponentValue) -> Date? {
        func isCurrent(_ date: Date) -> Bool {
            guard let selected = restrictedComponent(relativeTo: date) else { return false }
            return selected.component == current.component && selected.value == current.value
        }
        guard input.timeIntervalSinceReferenceDate.isFinite else { return nil }
        // For day plus a subset of hour/minute/second, the selector
        // traverses elapsed subday values, then aligned civil day values.
        // Each nonzero selected label occupies a contiguous interval on
        // its side of the anchor (the zero label spans the anchor).
        // In particular, range(of: .second, in: .day) describes a field's
        // values, NOT the elapsed length of the civil day. Search for a
        // changed value instead of guessing that conversion. This handles
        // DST overlap/gaps, offset transitions, and skipped smaller fields.
        let direction: Double = movingDown ? -1 : 1
        var distance: TimeInterval = 1
        for _ in 0..<20 {
            let edge = input.addingTimeInterval(direction * distance)
            guard edge.timeIntervalSinceReferenceDate.isFinite,
                  (movingDown ? edge < input : edge > input) else { break }
            if !isCurrent(edge) {
                return refineChangedBoundary(for: input, movingDown: movingDown, edge: edge, isCurrent: isCurrent)
            }
            distance *= 2
        }
        // Preserve the conservative step at Calendar's representational
        // limits if no changing bracket was found within the bounded search.
        let fallback = input.addingTimeInterval(direction)
        return (movingDown ? fallback < input : fallback > input) ? fallback : nil
    }

    private func refineChangedBoundary(for input: Date, movingDown: Bool, edge: Date,
                                       isCurrent: (Date) -> Bool) -> Date? {
        guard input.timeIntervalSinceReferenceDate.isFinite, edge.timeIntervalSinceReferenceDate.isFinite,
              (movingDown ? edge < input : edge > input), !isCurrent(edge) else { return nil }
        // Bisect the changed/unchanged bracket in ordered binary64 bit
        // space. The sign-aware key orders finite Date values, and takes
        // at most 64 probes even when the interval crosses the reference
        // epoch or covers a wide range of floating-point exponents.
        let signBit = UInt64(1) << 63
        func key(_ date: Date) -> UInt64 {
            let bits = date.timeIntervalSinceReferenceDate.bitPattern
            return bits & signBit != 0 ? ~bits : bits ^ signBit
        }
        func date(_ key: UInt64) -> Date {
            let bits = key & signBit != 0 ? key ^ signBit : ~key
            return Date(timeIntervalSinceReferenceDate: Double(bitPattern: bits))
        }
        var same = key(input)
        var changed = key(edge)
        while movingDown ? (same - changed > 1) : (changed - same > 1) {
            let lo = min(same, changed), hi = max(same, changed)
            let mid = lo + (hi - lo) / 2
            if isCurrent(date(mid)) { same = mid } else { changed = mid }
        }
        return date(changed)
    }

    public func discreteInput(before input: Date) -> Date? { discreteBoundary(for: input, movingDown: true) }

    public func discreteInput(after input: Date) -> Date? { discreteBoundary(for: input, movingDown: false) }

    public func input(before input: Date) -> Date? {
        let previous = input.addingTimeInterval(-inputUncertainty(at: input))
        return previous < input ? previous : nil
    }

    public func input(after input: Date) -> Date? {
        let next = input.addingTimeInterval(inputUncertainty(at: input))
        return next > input ? next : nil
    }

    // Distinguishable input step, not a calendar/display boundary. Adapted
    // from Swift Foundation 6.1 (7d4817bc), Date+AnchoredRelativeFormatStyle
    // and Date+ICU. Copyright (c) 2022–2023 Apple Inc. and the Swift project
    // authors; Apache 2.0 with Runtime Library Exception (LICENSE.md).
    private func inputUncertainty(at input: Date) -> TimeInterval {
        func dateLoss(_ date: Date) -> TimeInterval {
            let seconds = date.timeIntervalSinceReferenceDate
            return abs(seconds - seconds.nextDown)
        }
        func icuLoss(_ date: Date) -> TimeInterval {
            let milliseconds = date.timeIntervalSince1970 * 1000
            let previous = Date(timeIntervalSince1970: milliseconds.nextDown / 1000)
            return abs(date.timeIntervalSince(previous))
        }
        return 2 * (dateLoss(input) + icuLoss(input) + dateLoss(anchor) + icuLoss(anchor))
    }

    private static func mapUnitsStyle(_ style: UnitsStyle) -> RelativeDateTimeFormatter.UnitsStyle {
        switch style {
        case .wide: return .full
        case .spellOut: return .spellOut
        case .abbreviated: return .short
        case .narrow: return .abbreviated
        default: return .full
        }
    }

    private static func mapFormattingContext(_ context: FormatStyleCapitalizationContext) -> Formatter.Context {
        switch context {
        case .beginningOfSentence: return .beginningOfSentence
        case .listItem: return .listItem
        case .middleOfSentence: return .middleOfSentence
        case .standalone: return .standalone
        default: return .unknown
        }
    }
}
