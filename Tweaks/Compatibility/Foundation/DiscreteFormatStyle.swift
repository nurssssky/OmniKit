import Foundation

public protocol DiscreteFormatStyle<FormatInput, FormatOutput>: FormatStyle {
    func discreteInput(before input: FormatInput) -> FormatInput?
    func discreteInput(after input: FormatInput) -> FormatInput?
    func input(before input: FormatInput) -> FormatInput?
    func input(after input: FormatInput) -> FormatInput?
}

// Date neighbor semantics adapted from Swift Foundation 6.1,
// Sources/FoundationEssentials/Formatting/DiscreteFormatStyle.swift.
// Copyright (c) 2023 Apple Inc. and the Swift project authors.
// Apache 2.0 with Runtime Library Exception; see LICENSE.md.
public extension DiscreteFormatStyle where FormatInput == Date {
    func input(before input: Date) -> Date? {
        guard input > .distantPast else { return nil }
        return Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown)
    }

    func input(after input: Date) -> Date? {
        guard input < .distantFuture else { return nil }
        return Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp)
    }
}
