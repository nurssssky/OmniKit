import Foundation

// Every fixture has an ASCII host or an IP literal. The real parser and
// both initializers are compiled below; calling IDNA in this test is an
// error, not a substitute for the packaged native ICU bridge.
@_silgen_name("omnikit_idna")
func unexpectedIDNA(_ input: UnsafePointer<UInt8>, _ length: Int32,
                    _ output: UnsafeMutablePointer<UInt8>, _ capacity: Int32,
                    _ encode: Int32) -> Int32 {
    fatalError("ASCII-only port test unexpectedly reached IDNA")
}

@main
struct URLPortRepairHostTest {
    static func main() {
        var failures: [String] = []
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() { failures.append(message) }
        }

        // A legacy Foundation object may reject a lexical form it cannot
        // round-trip (for example leading zeroes or overflow). It must never
        // return a different authority after fixing an unrelated component.
        func checkWrappers(_ input: String, encode: Bool, expected: String,
                           requireSupport: Bool = false) {
            let url = omniURL(input, encode)?.absoluteString
            let components = omniURLComponents(input, encode)?.string
            check(url == expected || (!requireSupport && url == nil),
                  "URL changed \(input): \(String(describing: url))")
            check(components == expected || (!requireSupport && components == nil),
                  "URLComponents changed \(input): \(String(describing: components))")
        }

        let ports = ["42", "0042", "0", "65535", "9223372036854775807",
                     "9223372036854775808", "999999999999999999999999999999999999"]
        for host in ["fixture.invalid", "[::1]"] {
            for port in ports {
                let authority = "owner://\(host):\(port)"
                let clean = authority + "/a"
                for encode in [false, true] {
                    let parsed = RFC3986Parser.parse(urlString: clean, encodingInvalidCharacters: encode)
                    check(parsed?.urlString == clean, "Clean URI changed \(clean)")
                    check(parsed?.portString.map { String($0) } == port, "Clean port changed \(clean)")
                    checkWrappers(clean, encode: encode, expected: clean, requireSupport: port == "42")
                }

                // Path, query and fragment repair must each preserve all
                // digits, including lexical zeroes and overflow. No requests
                // are sent; these are synthetic URI value operations only.
                for (tail, repaired) in [("/a b", "/a%20b"), ("/a?q=x y", "/a?q=x%20y"),
                                         ("/a#x y", "/a#x%20y")] {
                    let input = authority + tail
                    let expected = authority + repaired
                    let strict = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: false)
                    check(strict == nil, "Strict parser accepted invalid \(input)")
                    check(omniURL(input, false) == nil, "Strict URL accepted invalid \(input)")
                    check(omniURLComponents(input, false) == nil, "Strict components accepted invalid \(input)")
                    let parsed = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: true)
                    check(parsed?.urlString == expected,
                          "Repair changed \(input): \(String(describing: parsed?.urlString))")
                    check(parsed?.portString.map { String($0) } == port, "Repair changed port \(input)")
                    checkWrappers(input, encode: true, expected: expected, requireSupport: port == "42")
                }
            }

            for port in ["42x", "-1", "+1", "%34%32", "٢"] {
                let input = "owner://\(host):\(port)/a b"
                for encode in [false, true] {
                    check(RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: encode) == nil,
                          "Invalid port accepted: \(input)")
                    check(omniURL(input, encode) == nil, "Invalid URL port accepted: \(input)")
                    check(omniURLComponents(input, encode) == nil, "Invalid components port accepted: \(input)")
                }
            }

            // Existing empty-port normalization is not affected by preserving
            // validated nonempty digit sequences.
            let empty = "owner://\(host):/a b"
            let expected = "owner://\(host)/a%20b"
            check(RFC3986Parser.parse(urlString: empty, encodingInvalidCharacters: true)?.urlString == expected,
                  "Empty-port repair changed policy: \(empty)")
            checkWrappers(empty, encode: true, expected: expected)
        }

        // Existing addressbook-specific nonnumeric port acceptance and
        // integer reconstruction are intentionally outside this change.
        for (port, suffix) in [("ignored", ""), ("+42", ":42"), ("-42", ":-42")] {
            let input = "addressbook://fixture.invalid:\(port)/a b"
            let expected = "addressbook://fixture.invalid\(suffix)/a%20b"
            check(RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: true)?.urlString == expected,
                  "Addressbook special-case changed: \(input)")
        }

        if failures.isEmpty {
            print("URL_PORT_REPAIR_HOST_PASS numeric=7 hosts=2 repairs=path,query,fragment strict=checked invalid=5 empty=unchanged addressbook=unchanged")
        } else {
            failures.prefix(12).forEach { print($0) }
            print("URL_PORT_REPAIR_HOST_FAIL count=\(failures.count)")
            exit(1)
        }
    }
}
