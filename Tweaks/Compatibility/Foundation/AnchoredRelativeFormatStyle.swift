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

    public func discreteInput(before input: Date) -> Date? {
        guard !allowedFields.isEmpty else { return nil }
        return input.addingTimeInterval(-1.0)
    }

    public func discreteInput(after input: Date) -> Date? {
        guard !allowedFields.isEmpty else { return nil }
        return input.addingTimeInterval(1.0)
    }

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
