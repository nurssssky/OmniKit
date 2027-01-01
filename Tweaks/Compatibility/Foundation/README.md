# Experimental Foundation adapter

This arm64 library supplies 35 Foundation exports covering Claude's and Sora's
missing Foundation symbols on iOS 16:

- `JSONDecoder.decode(_:from:configuration:)` (`JSONDecoderConfiguration.swift`)
- `URLComponents.init(string:encodingInvalidCharacters:)`
- `URL.init(string:encodingInvalidCharacters:)`
- `String.data(using:allowLossyConversion:)`
- `String.init(_characters:)` (`AttributedString.CharacterView`)
- `AttributedString.CharacterView._count`
- `AttributedString.CharacterView._index(_:offsetBy:)`
- `AttributedString.CharacterView._index(_:offsetBy:limitedBy:)`
- `AttributedString.UnicodeScalarView._distance(from:to:)`
- `DiscreteFormatStyle` protocol and `Date` defaults (`DiscreteFormatStyle.swift`)
- `Date.FormatStyle.attributedStyle` / `Date.FormatStyle.Attributed`
  (`DateAttributedFormatStyle.swift`, forwarding to iOS 15 `Date.AttributedStyle`)
- `Date.AnchoredRelativeFormatStyle` (`AnchoredRelativeFormatStyle.swift`,
  backed by `RelativeDateTimeFormatter` relative to `anchor`)
- `FloatingPointFormatStyle.Currency.notation(_:)` (`CurrencyNotation.swift`,
  returning `self` because iOS 16 lacks currency notation configuration)

`URLParser.swift` is adapted from Swift Foundation `swift-6.0-RELEASE` under
the Apache 2.0 License with the Runtime Library Exception; see `LICENSE.md`.

Build on Linux with the Theos iOS 16.5 SDK and Swift 5.8 toolchain by setting
`OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and `OMNIKIT_EXPERIMENTAL_FOUNDATION=1`
when running `make package`. Clients must explicitly link
`@rpath/libOmniKitFoundation.dylib`; it is excluded from ordinary and
early-launch packages.

## Known limits

- `IDNA.c` caps host inputs at 1 MiB (`1,048,576` bytes) and retries on
  `U_BUFFER_OVERFLOW_ERROR` when the transcoded host expands.
- Against a 4,096-row differential matrix (`2,048` inputs in strict and
  encoding modes) compared to modern Foundation, `URLComponents` matched all
  fields on 4,078 rows before lifting the 2048-byte IDNA cap (18 rejected:
  empty ports, host inputs longer than 2048 bytes, and 4 password strings).
  With the cap lifted, the 2100-byte host regression passes on device.
- `URL.init(string:encodingInvalidCharacters:)` currently delegates through
  `RFC3986Parser` and `URL(string:)`, which differed from modern Foundation
  on 81 of the 4,096 matrix rows (percent-escape preservation and relative
  colon handling).
- `FloatingPointFormatStyle.Currency.notation(_:)` returns `self` without
  changing formatting because iOS 16's `CurrencyFormatStyleConfiguration` has no
  `notation` field.
- `Date.AnchoredRelativeFormatStyle` formats the anchor relative to the input.
  Empty `allowedFields` yields no text or display boundaries. For a strict
  nonempty subset, formatting selects a single signed calendar component
  before handing it to `RelativeDateTimeFormatter.localizedString(from:)`.
  The selection follows [Swift Foundation 6.2](https://github.com/swiftlang/swift-foundation/blob/swift-6.2-RELEASE/Sources/FoundationInternationalization/Formatting/Date/Date%2BRelativeFormatStyle.swift#L173-L299)
  (Apache 2.0 with Runtime Library Exception; see [LICENSE.md](LICENSE.md)).
  Linux tests exercise Calendar and the selected component, not iOS localized
  output. With all fields the native date-pair formatter remains in use.
  For a single field or contiguous subday fields (hour/minute, minute/second,
  or all three), `discreteInput(before:)` and `discreteInput(after:)` compute
  [calendar display boundaries](https://github.com/swiftlang/swift-foundation/blob/swift-6.2-RELEASE/Sources/FoundationInternationalization/Formatting/Date/Date%2BAnchoredRelativeFormatStyle.swift#L120-L290)
  from the selected component. Other nonempty sets retain the one-second
  fallback. In particular, treating Calendar's field range as a conversion
  ratio can skip intervening outputs (e.g. years/seconds). With all fields
  selected, the native date-pair formatter's transitions are unverified. The distinct `input(before:)` /
  `input(after:)` methods account for Date/ICU conversion precision.
- Symbol aliases are declared explicitly in `aliases.txt`.
- `tests/foundation/test-packaged-device.sh` verifies explicit linkage and
  runtime behavior on `iPad6,4` (`iPadOS 16.7.16`, package `0.0.1-55+debug`).
