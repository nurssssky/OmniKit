// Exercise the real Swift 5.8 provider directly in a standalone Linux
// executable. No SDK, package, app or Darwin runtime is involved.
#if !os(Linux) || !compiler(>=5.8) || compiler(>=5.9)
#error("This test requires a native Linux Swift 5.8 compiler")
#endif

// Swift 6's String._validate rejects ill-formed input rather than repairing
// it, and retains the decoded scalar sequence (not just canonically equal
// text). See StringCreate.swift in the public swift-6.0-RELEASE stdlib.
private struct Checks {
    var valid = 0
    var invalid = 0

    mutating func buffer<E: Unicode.Encoding>(_ input: UnsafeBufferPointer<E.CodeUnit>,
                                               as encoding: E.Type, expected: [UInt32]?) {
        let actual = String._validate(input, as: encoding)
        // String's Equatable is normalization-insensitive. Compare scalars
        // to catch replacement, dropped NUL/BOM and unintended normalization.
        guard actual?.unicodeScalars.map({ $0.value }) == expected else {
            fatalError("\(encoding) validation mismatch: \(Array(input)), expected \(String(describing: expected)), got \(String(describing: actual))")
        }
        if expected == nil { invalid += 1 } else { valid += 1 }
    }

    mutating func check<E: Unicode.Encoding>(_ input: [E.CodeUnit], as encoding: E.Type,
                                              expected: [UInt32]?) {
        input.withUnsafeBufferPointer { buffer($0, as: encoding, expected: expected) }
    }

    func report(_ encoding: String) {
        precondition(valid > 0 && invalid > 0)
        print("STRING_VALIDATION_\(encoding)_PASS valid=\(valid) invalid=\(invalid)")
    }
}

private func isScalar(_ value: UInt32) -> Bool {
    value <= 0x10FFFF && !(0xD800...0xDFFF).contains(value)
}

// Independent numeric UTF-8 grammar: classify the lead, accumulate the
// continuation payload, reject overlong values, surrogates and scalars above
// U+10FFFF. No String decoding, Unicode.Encoding parser or provider helper is
// used to construct the expectation.
private func strictUTF8(_ bytes: [UInt8]) -> [UInt32]? {
    var scalars: [UInt32] = []
    var i = 0
    while i < bytes.count {
        let lead = bytes[i]
        if lead < 0x80 {
            scalars.append(UInt32(lead))
            i += 1
            continue
        }
        let width: Int, minimum: UInt32, mask: UInt8
        switch lead {
        case 0xC0...0xDF: (width, minimum, mask) = (2, 0x80, 0x1F)
        case 0xE0...0xEF: (width, minimum, mask) = (3, 0x800, 0x0F)
        case 0xF0...0xF7: (width, minimum, mask) = (4, 0x10000, 0x07)
        default: return nil
        }
        guard width <= bytes.count - i else { return nil }
        var scalar = UInt32(lead & mask)
        for offset in 1..<width {
            let byte = bytes[i + offset]
            guard (0x80...0xBF).contains(byte) else { return nil }
            scalar = (scalar << 6) | UInt32(byte & 0x3F)
        }
        guard scalar >= minimum && isScalar(scalar) else { return nil }
        scalars.append(scalar)
        i += width
    }
    return scalars
}

@main
private struct StringValidationHost {
    static func main() {
        let scalars: [UInt32] = [0, 0x41, 0xFEFF, 0x65, 0x301, 0xFFFE, 0xFFFF, 0x1F680, 0x10FFFF]
        let mixed = String(String.UnicodeScalarView(scalars.map { Unicode.Scalar($0)! }))
        let bytes = Array(mixed.utf8), words = Array(mixed.utf16)

        var utf8 = Checks()
        func checkUTF8(_ input: [UInt8]) { utf8.check(input, as: UTF8.self, expected: strictUTF8(input)) }
        utf8.buffer(UnsafeBufferPointer(start: nil, count: 0), as: UTF8.self, expected: [])
        checkUTF8([])
        // Every one- and two-byte bit pattern, and every three- or four-byte
        // lead/continuation-shaped pattern (including all truncated prefixes,
        // overlong encodings, encoded surrogates, and out-of-range values).
        for first in UInt8.min...UInt8.max {
            checkUTF8([first])
            for second in UInt8.min...UInt8.max { checkUTF8([first, second]) }
        }
        for first: UInt8 in 0xE0...0xF7 {
            for second: UInt8 in 0x80...0xBF {
                for third: UInt8 in 0x80...0xBF {
                    checkUTF8([first, second, third])
                    if first >= 0xF0 {
                        for fourth: UInt8 in 0x80...0xBF { checkUTF8([first, second, third, fourth]) }
                    }
                }
            }
        }
        // Sweep every possible next byte at each required continuation
        // position using representatives of the lead's distinct boundary
        // classes. Also test malformed input after valid text and before NUL.
        let prefixes: [[UInt8]] = [
            [0xC2], [0xDF], [0xE0], [0xE1], [0xED], [0xEF], [0xF0], [0xF1], [0xF4],
            [0xE0, 0xA0], [0xE1, 0x80], [0xED, 0x9F], [0xEF, 0xBF],
            [0xF0, 0x90], [0xF1, 0x80], [0xF4, 0x8F],
            [0xF0, 0x90, 0x80], [0xF1, 0x80, 0x80], [0xF4, 0x8F, 0xBF],
        ]
        for prefix in prefixes {
            for byte in UInt8.min...UInt8.max {
                let malformedOrComplete = prefix + [byte]
                checkUTF8(malformedOrComplete)
                checkUTF8([0x41] + malformedOrComplete + [0])
            }
        }
        for lead: UInt8 in 0xF8...0xFF { checkUTF8([lead, 0x80, 0x80, 0x80, 0x80, 0x80]) }
        utf8.check(bytes, as: UTF8.self, expected: scalars)
        checkUTF8(bytes + [0xED, 0xA0, 0x80])
        checkUTF8(bytes + [0xF0, 0x9F, 0x92])
        utf8.report("UTF8")

        var utf16 = Checks()
        utf16.buffer(UnsafeBufferPointer(start: nil, count: 0), as: UTF16.self, expected: [])
        utf16.check([], as: UTF16.self, expected: [])
        // Every single code unit; isolated surrogate values also surrounded
        // by valid BMP text so a validating implementation cannot return a
        // partially decoded prefix or silently skip the invalid unit.
        for word in UInt16.min...UInt16.max {
            let scalar = UInt32(word)
            if isScalar(scalar) { utf16.check([word], as: UTF16.self, expected: [scalar]) }
            else {
                utf16.check([word], as: UTF16.self, expected: nil)
                utf16.check([0x41, word, 0], as: UTF16.self, expected: nil)
            }
        }
        // Every possible well-formed surrogate pair, including boundaries.
        for high: UInt16 in 0xD800...0xDBFF {
            for low: UInt16 in 0xDC00...0xDFFF {
                let scalar = 0x10000 + (UInt32(high) - 0xD800) * 0x400 + UInt32(low) - 0xDC00
                utf16.check([high, low], as: UTF16.self, expected: [scalar])
            }
            utf16.check([high, 0xD800], as: UTF16.self, expected: nil)
            utf16.check([0xDC00, high], as: UTF16.self, expected: nil)
        }
        for low: UInt16 in 0xDC00...0xDFFF { utf16.check([low, 0xDFFF], as: UTF16.self, expected: nil) }
        utf16.check(words, as: UTF16.self, expected: scalars)
        utf16.check(words + [0xDBFF], as: UTF16.self, expected: nil)
        utf16.report("UTF16")

        var utf32 = Checks()
        utf32.buffer(UnsafeBufferPointer(start: nil, count: 0), as: UTF32.self, expected: [])
        utf32.check([], as: UTF32.self, expected: [])
        // All scalar values, plus every surrogate code point interpreted as
        // UTF-32 (never scalar values). Exercise overflow-range bit patterns
        // across the remainder of UInt32, including the largest value.
        for value: UInt32 in 0...0x110000 {
            utf32.check([value], as: UTF32.self, expected: isScalar(value) ? [value] : nil)
        }
        for value: UInt32 in [0x110001, 0x1FFFFF, 0x200000, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF] {
            utf32.check([value], as: UTF32.self, expected: nil)
            utf32.check([0, value, 0x41], as: UTF32.self, expected: nil)
        }
        var bits: UInt32 = 0xC0FFEE
        for _ in 0..<4096 {
            bits = bits &* 1664525 &+ 1013904223
            utf32.check([bits], as: UTF32.self, expected: isScalar(bits) ? [bits] : nil)
        }
        utf32.check(scalars, as: UTF32.self, expected: scalars)
        utf32.check(scalars + [0xD800], as: UTF32.self, expected: nil)
        utf32.report("UTF32")

        // Swift 6 also has an explicit ASCII path, whereas the provider
        // delegates to the legacy generic decoder for every encoding.
        var ascii = Checks()
        ascii.buffer(UnsafeBufferPointer(start: nil, count: 0), as: Unicode.ASCII.self, expected: [])
        for byte in UInt8.min...UInt8.max {
            let expected: [UInt32]? = byte < 0x80 ? [UInt32(byte)] : nil
            ascii.check([byte], as: Unicode.ASCII.self, expected: expected)
            ascii.check([0x41, byte, 0], as: Unicode.ASCII.self,
                        expected: expected.map { [0x41] + $0 + [0] })
        }
        ascii.report("ASCII")
        print("STRING_VALIDATION_HOST_PASS cases=\(utf8.valid + utf8.invalid + utf16.valid + utf16.invalid + utf32.valid + utf32.invalid + ascii.valid + ascii.invalid) ios_build=not-tested")
    }
}
