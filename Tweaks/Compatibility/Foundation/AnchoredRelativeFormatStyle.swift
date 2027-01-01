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
        return formatter.localizedString(for: anchor, relativeTo: input)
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
