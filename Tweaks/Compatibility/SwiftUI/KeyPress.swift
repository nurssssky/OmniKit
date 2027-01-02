import SwiftUI
import UIKit

extension KeyEquivalent: Hashable {
    public static func == (a: KeyEquivalent, b: KeyEquivalent) -> Bool { a.character == b.character }
    public func hash(into hasher: inout Hasher) { hasher.combine(character) }
}

public struct KeyPress: CustomDebugStringConvertible, @unchecked Sendable {
    public struct Phases: OptionSet, Sendable, CustomDebugStringConvertible {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let down = Self(rawValue: 1)
        public static let `repeat` = Self(rawValue: 2)
        public static let up = Self(rawValue: 4)
        public static let all: Self = [.down, .repeat, .up]

        public var debugDescription: String {
            var names: [String] = []
            if contains(.down) { names.append("down") }
            if contains(.repeat) { names.append("repeat") }
            if contains(.up) { names.append("up") }
            return names.joined(separator: ", ")
        }
    }

    public enum Result: Hashable, Sendable {
        case handled, ignored
    }

    public let phase: Phases
    public let key: KeyEquivalent
    public let characters: String
    public let modifiers: EventModifiers

    public var debugDescription: String {
        "KeyPress(\(phase.debugDescription), \(key.character.debugDescription), \(modifiers))"
    }

    @MainActor
    init?(_ input: UIKey, phase: Phases) {
        switch input.keyCode {
        case .keyboardReturnOrEnter, .keyboardReturn, .keypadEnter: key = .return
        case .keyboardEscape: key = .escape
        case .keyboardTab: key = .tab
        case .keyboardSpacebar: key = .space
        case .keyboardDeleteOrBackspace: key = .delete
        case .keyboardDeleteForward: key = .deleteForward
        case .keyboardClear: key = .clear
        case .keyboardHome: key = .home
        case .keyboardEnd: key = .end
        case .keyboardPageUp: key = .pageUp
        case .keyboardPageDown: key = .pageDown
        case .keyboardUpArrow: key = .upArrow
        case .keyboardDownArrow: key = .downArrow
        case .keyboardLeftArrow: key = .leftArrow
        case .keyboardRightArrow: key = .rightArrow
        default:
            guard let character = input.charactersIgnoringModifiers.first else { return nil }
            key = KeyEquivalent(character)
        }
        let flags = input.modifierFlags
        var modifiers = EventModifiers()
        if flags.contains(.alphaShift) { modifiers.insert(.capsLock) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.alternate) { modifiers.insert(.option) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.numericPad) { modifiers.insert(.numericPad) }
        self.modifiers = modifiers
        self.phase = phase
        characters = input.charactersIgnoringModifiers
    }
}
