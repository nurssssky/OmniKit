import Foundation

public protocol DiscreteFormatStyle<FormatInput, FormatOutput>: FormatStyle {
    func discreteInput(before input: FormatInput) -> FormatInput?
    func discreteInput(after input: FormatInput) -> FormatInput?
    func input(before input: FormatInput) -> FormatInput?
    func input(after input: FormatInput) -> FormatInput?
}

// Adjacent-input semantics adapted from Swift Foundation 6.1 and 6.2,
// Sources/FoundationEssentials/Formatting/DiscreteFormatStyle.swift.
// Copyright (c) 2023 Apple Inc. and the Swift project authors.
// Apache 2.0 with Runtime Library Exception; see LICENSE.md.
public extension DiscreteFormatStyle where FormatInput: FloatingPoint {
    func input(before input: FormatInput) -> FormatInput? {
        guard input > -FormatInput.infinity else { return nil }
        return input.nextDown
    }

    func input(after input: FormatInput) -> FormatInput? {
        guard input < FormatInput.infinity else { return nil }
        return input.nextUp
    }
}

public extension DiscreteFormatStyle where FormatInput: FixedWidthInteger {
    func input(before input: FormatInput) -> FormatInput? {
        guard input > FormatInput.min else { return nil }
        return input - 1
    }

    func input(after input: FormatInput) -> FormatInput? {
        guard input < FormatInput.max else { return nil }
        return input + 1
    }
}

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

public extension DiscreteFormatStyle where FormatInput == Duration {
    func input(before input: Duration) -> Duration? {
        guard input > .seconds(Int64.min) else { return nil }
        return input - Duration(secondsComponent: 0, attosecondsComponent: 1)
    }

    func input(after input: Duration) -> Duration? {
        guard input < .seconds(Int64.max) else { return nil }
        return input + Duration(secondsComponent: 0, attosecondsComponent: 1)
    }
}
