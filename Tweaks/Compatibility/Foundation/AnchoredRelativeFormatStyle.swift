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
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.unitsStyle = Self.mapUnitsStyle(unitsStyle)
        formatter.dateTimeStyle = presentation == .named ? .named : .numeric
        formatter.formattingContext = Self.mapFormattingContext(capitalizationContext)
        return formatter.localizedString(for: input, relativeTo: anchor)
    }

    public func discreteInput(before input: Date) -> Date? {
        input.addingTimeInterval(-1.0)
    }

    public func discreteInput(after input: Date) -> Date? {
        input.addingTimeInterval(1.0)
    }

    public func input(before input: Date) -> Date? {
        discreteInput(before: input)
    }

    public func input(after input: Date) -> Date? {
        discreteInput(after: input)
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
