import Foundation

public struct OmniDateFormatStyleAttributed: FormatStyle, Sendable, Hashable {
    public typealias FormatInput = Date
    public typealias FormatOutput = AttributedString

    private var base: Date.FormatStyle

    public init(base: Date.FormatStyle) {
        self.base = base
    }

    public func format(_ value: Date) -> AttributedString {
        base.attributed.format(value)
    }

    public func locale(_ locale: Locale) -> OmniDateFormatStyleAttributed {
        var copy = self
        copy.base.locale = locale
        return copy
    }
}

public extension Date.FormatStyle {
    var attributedStyle: OmniDateFormatStyleAttributed {
        OmniDateFormatStyleAttributed(base: self)
    }
}
