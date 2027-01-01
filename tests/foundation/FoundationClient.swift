import Foundation

@_silgen_name("$sSS10FoundationE11_charactersSSAA16AttributedStringV13CharacterViewV_tcfC")
private func initStringFromCharacters(_ characters: AttributedString.CharacterView) -> String

private struct ScaledNumber: DecodableWithConfiguration {
    let scaled: Int
    init(from decoder: Decoder, configuration factor: Int) throws {
        let container = try decoder.singleValueContainer()
        self.scaled = try container.decode(Int.self) * factor
    }
}

@main
struct FoundationClient {
    static func main() throws {
        let input = "Cafe\u{301}👩🏽‍💻!"
        let characters = AttributedString(input).characters
        precondition(characters.count == 6)
        let emoji = characters.index(characters.startIndex, offsetBy: 4)
        precondition(characters[emoji] == "👩🏽‍💻")
        let back = characters.index(characters.endIndex, offsetBy: -2, limitedBy: characters.startIndex)
        precondition(back == emoji)
        let beyond = characters.index(emoji, offsetBy: 3, limitedBy: characters.startIndex == emoji ? characters.startIndex : characters.endIndex)
        precondition(beyond == nil)
        let scalars = AttributedString(input).unicodeScalars
        let distance = scalars.distance(from: scalars.startIndex, to: scalars.endIndex)
        precondition(distance == input.unicodeScalars.count)
        precondition(scalars.distance(from: scalars.endIndex, to: scalars.startIndex) == -distance)
        precondition(initStringFromCharacters(characters).utf8.elementsEqual(input.utf8))
        precondition(String(characters).utf8.elementsEqual(input.utf8))
        print("CHARACTERS_PASS graphemes=6 scalars=\(distance) limited=nil")

        precondition(input.data(using: .utf8) == Data(input.utf8))
        precondition(input.data(using: .ascii) == nil)
        precondition(input.data(using: .ascii, allowLossyConversion: true) != nil)
        precondition("".data(using: .utf8) == Data())
        precondition("a\0b".data(using: .utf8) == Data([97, 0, 98]))
        print("ENCODING_PASS utf8 ascii lossy empty nul")

        let components = URLComponents(string: "https://example.org/a b?e=é#z", encodingInvalidCharacters: true)
        precondition(components?.string == "https://example.org/a%20b?e=%C3%A9#z")
        let semi = URLComponents(string: "https://example.org/a;b", encodingInvalidCharacters: false)
        precondition(semi?.percentEncodedPath == "/a;b")
        let strict = URLComponents(string: "https://example.org/a b", encodingInvalidCharacters: false)
        precondition(strict == nil)
        let url = URL(string: "https://example.org/a b", encodingInvalidCharacters: true)
        precondition(url?.absoluteString == "https://example.org/a%20b")
        let longHost = String(repeating: "a", count: 2100) + ".example"
        let longURLString = "https://\(longHost)/"
        let longStrict = URLComponents(string: longURLString, encodingInvalidCharacters: false)
        precondition(longStrict?.string == longURLString && longStrict?.host == nil && longStrict?.percentEncodedHost == nil)
        let longEncoded = URLComponents(string: longURLString, encodingInvalidCharacters: true)
        precondition(longEncoded?.string == longURLString && longEncoded?.host == nil && longEncoded?.percentEncodedHost == nil)
        let decoded = try JSONDecoder().decode(ScaledNumber.self, from: Data("21".utf8), configuration: 2)
        precondition(decoded.scaled == 42)
        print("URL_PASS componentEncoding semicolon strict URL longHost jsonConfig=42")

        let currency = FloatingPointFormatStyle<Double>.Currency(code: "USD", locale: Locale(identifier: "en_US"))
            .notation(.automatic)
        precondition(currency.format(12.5).contains("12.50"))

        let anchor = Date(timeIntervalSince1970: 1_700_000_000)
        let dateStyle = Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "en_US"), timeZone: TimeZone(secondsFromGMT: 0)!)
        let attributed = dateStyle.attributedStyle.format(anchor)
        precondition(!String(attributed.characters).isEmpty)

        let rel = Date.AnchoredRelativeFormatStyle(
            anchor: anchor,
            presentation: .numeric,
            unitsStyle: .wide,
            locale: Locale(identifier: "en_US"),
            calendar: Calendar(identifier: .gregorian),
            capitalizationContext: .standalone
        ).locale(Locale(identifier: "en_US"))
        let relWithFields = Date.AnchoredRelativeFormatStyle(
            anchor: anchor,
            allowedFields: [.minute],
            presentation: .numeric,
            unitsStyle: .wide,
            locale: Locale(identifier: "en_US"),
            calendar: Calendar(identifier: .gregorian),
            capitalizationContext: .standalone
        )
        let twoHoursLater = anchor.addingTimeInterval(7200)
        let relText = rel.format(twoHoursLater)
        let past = relText.lowercased()
        let future = rel.format(anchor.addingTimeInterval(-7200)).lowercased()
        precondition(past.contains("2") && past.contains("hour") && past.hasSuffix("ago"), "relText=\(relText)")
        precondition(future.hasPrefix("in") && future.contains("2") && future.contains("hour"))
        let legacy = RelativeDateTimeFormatter()
        legacy.locale = Locale(identifier: "en_US")
        legacy.calendar = Calendar(identifier: .gregorian)
        legacy.unitsStyle = .full
        legacy.dateTimeStyle = .numeric
        legacy.formattingContext = .standalone
        precondition(relWithFields.format(twoHoursLater) == legacy.localizedString(from: DateComponents(minute: -120)))
        precondition(relWithFields.format(anchor) == legacy.localizedString(from: DateComponents(minute: 0)))
        precondition(relWithFields.discreteInput(before: anchor) == anchor.addingTimeInterval(-29.5))
        precondition(relWithFields.discreteInput(after: anchor) == anchor.addingTimeInterval(29.5))
        let noFields = Date.AnchoredRelativeFormatStyle(anchor: anchor, allowedFields: [])
        precondition(noFields.format(twoHoursLater).isEmpty)
        precondition(noFields.discreteInput(before: twoHoursLater) == nil)
        precondition(noFields.discreteInput(after: twoHoursLater) == nil)
        precondition(rel.discreteInput(after: anchor) == anchor.addingTimeInterval(1.0))
        precondition(rel.discreteInput(before: anchor) == anchor.addingTimeInterval(-1.0))

        let stepped = stepDiscrete(rel, at: anchor)
        precondition(stepped.0 == anchor.addingTimeInterval(-1.0) && stepped.1 == anchor.addingTimeInterval(1.0))
        precondition(stepped.2?.timeIntervalSinceReferenceDate.bitPattern == 0x41c582143ffffff4)
        precondition(stepped.3?.timeIntervalSinceReferenceDate.bitPattern == 0x41c582144000000c)
        print("FORMAT_STYLES_PASS currency=ok attributed=ok anchored=\(relText) discrete=ok")
    }

    @inline(never)
    static func stepDiscrete<S: DiscreteFormatStyle>(_ style: S, at value: S.FormatInput) -> (S.FormatInput?, S.FormatInput?, S.FormatInput?, S.FormatInput?) {
        (
            style.discreteInput(before: value),
            style.discreteInput(after: value),
            style.input(before: value),
            style.input(after: value)
        )
    }
}
