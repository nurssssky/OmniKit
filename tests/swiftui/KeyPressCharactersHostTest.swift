import Foundation

// Only value shapes used by the production KeyPress initializer. These do
// not represent UIKit events, focus, hardware, or a SwiftUI recognizer.
public struct KeyEquivalent: Sendable {
    public let character: Character
    public init(_ character: Character) { self.character = character }
    public static let `return` = Self("\r"), escape = Self("\u{1B}"), tab = Self("\t"), space = Self(" ")
    public static let delete = Self("\u{7F}"), deleteForward = Self("\u{F728}")
    public static let home = Self("\u{F729}"), end = Self("\u{F72B}"), pageUp = Self("\u{F72C}"), pageDown = Self("\u{F72D}")
    public static let upArrow = Self("\u{F700}"), downArrow = Self("\u{F701}"), leftArrow = Self("\u{F702}"), rightArrow = Self("\u{F703}")
}

public struct EventModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let capsLock = Self(rawValue: 1), shift = Self(rawValue: 2), control = Self(rawValue: 4)
    public static let option = Self(rawValue: 8), command = Self(rawValue: 16), numericPad = Self(rawValue: 32)
}

enum UIKeyboardHIDUsage {
    case keyboardReturnOrEnter, keyboardReturn, keypadEnter, keyboardEscape, keyboardTab, keyboardSpacebar
    case keyboardDeleteOrBackspace, keyboardDeleteForward, keyboardHome, keyboardEnd, keyboardPageUp, keyboardPageDown
    case keyboardUpArrow, keyboardDownArrow, keyboardLeftArrow, keyboardRightArrow, keyboardA
}

struct UIKeyModifierFlags: OptionSet {
    let rawValue: Int
    static let alphaShift = Self(rawValue: 1), shift = Self(rawValue: 2), control = Self(rawValue: 4)
    static let alternate = Self(rawValue: 8), command = Self(rawValue: 16), numericPad = Self(rawValue: 32)
}

struct UIKey {
    let keyCode: UIKeyboardHIDUsage
    let characters: String
    let charactersIgnoringModifiers: String
    let modifierFlags: UIKeyModifierFlags
}

@main
struct KeyPressCharactersHostTest {
    @MainActor static func main() {
        let shifted = UIKey(keyCode: .keyboardA, characters: "A", charactersIgnoringModifiers: "a",
                            modifierFlags: [.shift, .command])
        let unshifted = UIKey(keyCode: .keyboardA, characters: "a", charactersIgnoringModifiers: "a",
                              modifierFlags: [])
        let samples: [(KeyPress.Phases, UIKey)] = [(.down, shifted), (.repeat, shifted), (.up, unshifted)]
        let values = samples.compactMap { KeyPress($0.1, phase: $0.0) }
        let phases = values.map { $0.phase }
        let expectedPhases: [KeyPress.Phases] = [.down, .repeat, .up]
        let characters = values.map { $0.characters }
        let keys = values.map { $0.key.character }
        let matches = values.filter { $0.characters.unicodeScalars.contains(where: CharacterSet.lowercaseLetters.contains) }
        let flags = values.map { $0.modifiers }
        guard characters == ["a", "a", "a"], keys == ["a", "a", "a"],
              phases == expectedPhases, matches.map({ $0.phase }) == expectedPhases,
              flags == [[.shift, .command], [.shift, .command], []] else {
            print("KEYPRESS_CHARACTERS_HOST_FAIL: characters=\(characters) lowercasePhases=\(matches.map { $0.phase })")
            exit(1)
        }
        print("KEYPRESS_CHARACTERS_HOST_PASS unmodified=down,repeat,up shiftCommand=separate lowercase=stable")
    }
}
