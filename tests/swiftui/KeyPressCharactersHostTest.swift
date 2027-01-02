import Foundation

// Only value shapes used by the production KeyPress initializer. These do
// not represent UIKit events, focus, hardware, or a SwiftUI recognizer.
public struct KeyEquivalent: Sendable {
    public let character: Character
    public init(_ character: Character) { self.character = character }
    public static let `return` = Self("\r"), escape = Self("\u{1B}"), tab = Self("\t"), space = Self(" ")
    public static let delete = Self("\u{8}"), deleteForward = Self("\u{F728}"), clear = Self("\u{F739}")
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
    case keyboardDeleteOrBackspace, keyboardDeleteForward, keyboardClear, keyboardHome, keyboardEnd, keyboardPageUp, keyboardPageDown
    case keyboardUpArrow, keyboardDownArrow, keyboardLeftArrow, keyboardRightArrow, keyboardA
}

struct UIKeyModifierFlags: OptionSet {
    let rawValue: Int
    // Distinct synthetic bit positions ensure a raw-value cast cannot
    // masquerade as mapping named UIKit flags to named SwiftUI modifiers.
    static let alphaShift = Self(rawValue: 1 << 8), shift = Self(rawValue: 1 << 9), control = Self(rawValue: 1 << 10)
    static let alternate = Self(rawValue: 1 << 11), command = Self(rawValue: 1 << 12), numericPad = Self(rawValue: 1 << 13)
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
        // The named special keys are public KeyEquivalent values, not
        // necessarily characters returned by a non-printing hardware key.
        let special: [(UIKeyboardHIDUsage, KeyEquivalent)] = [
            (.keyboardReturnOrEnter, .return), (.keyboardReturn, .return), (.keypadEnter, .return),
            (.keyboardEscape, .escape), (.keyboardTab, .tab), (.keyboardSpacebar, .space),
            (.keyboardDeleteOrBackspace, .delete), (.keyboardDeleteForward, .deleteForward),
            (.keyboardClear, .clear), (.keyboardHome, .home), (.keyboardEnd, .end),
            (.keyboardPageUp, .pageUp), (.keyboardPageDown, .pageDown),
            (.keyboardUpArrow, .upArrow), (.keyboardDownArrow, .downArrow),
            (.keyboardLeftArrow, .leftArrow), (.keyboardRightArrow, .rightArrow),
        ]
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) {
            if !condition { failures.append(label) }
        }
        for (code, expectedKey) in special {
            let input = UIKey(keyCode: code, characters: "", charactersIgnoringModifiers: "",
                              modifierFlags: [.shift, .numericPad])
            for phase in expectedPhases {
                let value = KeyPress(input, phase: phase)
                check(value?.key == expectedKey && value?.phase == phase &&
                      value?.characters == "" && value?.modifiers == [.shift, .numericPad],
                      "special key \(code) phase \(phase)")
            }
        }

        let pairs: [(UIKeyModifierFlags, EventModifiers)] = [
            (.alphaShift, .capsLock), (.shift, .shift), (.control, .control),
            (.alternate, .option), (.command, .command), (.numericPad, .numericPad),
        ]
        for mask in 0..<(1 << pairs.count) {
            // Unknown flag bits must not fabricate any EventModifiers.
            var flags = UIKeyModifierFlags(rawValue: 1 << 15)
            var expected: EventModifiers = []
            for (index, pair) in pairs.enumerated() where mask & (1 << index) != 0 {
                flags.insert(pair.0)
                expected.insert(pair.1)
            }
            let input = UIKey(keyCode: .keyboardA, characters: "A", charactersIgnoringModifiers: "a",
                              modifierFlags: flags)
            let value = KeyPress(input, phase: .down)
            check(value?.characters == "a" && value?.modifiers == expected, "modifier mask \(mask)")
        }

        // Preserve the unmodified grapheme and its exact original scalar
        // sequence; the KeyEquivalent compares as a Swift Character.
        let grapheme = "e\u{301}"
        let unicode = UIKey(keyCode: .keyboardA, characters: "É", charactersIgnoringModifiers: grapheme,
                            modifierFlags: [.shift])
        let value = KeyPress(unicode, phase: .repeat)
        check(value.map { Array($0.characters.utf8) } == Array(grapheme.utf8), "unmodified grapheme bytes")
        check(value?.key == KeyEquivalent("é"), "canonically equivalent key")
        check(Set([KeyEquivalent(Character(grapheme)), KeyEquivalent("é")]).count == 1, "key hash equality")
        check(KeyPress.Phases.all == [.down, .repeat, .up] &&
              KeyPress.Phases.down.intersection(.up).isEmpty &&
              KeyPress.Phases.repeat.intersection([.down, .up]).isEmpty, "phase options")
        check(Set([KeyPress.Result.handled, .ignored, .handled]).count == 2, "result equality")

        if !failures.isEmpty {
            for failure in failures { print("KEYPRESS_MAPPING_HOST_FAIL: \(failure)") }
            exit(1)
        }
        print("KEYPRESS_CHARACTERS_HOST_PASS unmodified=down,repeat,up shiftCommand=separate lowercase=stable")
        print("KEYPRESS_MAPPING_HOST_PASS special=\(special.count * expectedPhases.count) masks=64 grapheme=preserved")
    }
}
