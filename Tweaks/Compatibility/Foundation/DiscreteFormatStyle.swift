import Foundation

public protocol DiscreteFormatStyle<FormatInput, FormatOutput>: FormatStyle {
    func discreteInput(before input: FormatInput) -> FormatInput?
    func discreteInput(after input: FormatInput) -> FormatInput?
    func input(before input: FormatInput) -> FormatInput?
    func input(after input: FormatInput) -> FormatInput?
}

public extension DiscreteFormatStyle where FormatInput == Date {
    func input(before input: Date) -> Date? {
        discreteInput(before: input)
    }

    func input(after input: Date) -> Date? {
        discreteInput(after: input)
    }
}
