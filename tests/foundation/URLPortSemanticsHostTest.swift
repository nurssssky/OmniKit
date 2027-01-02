import Foundation

// Every URI is a local synthetic value. The real parser and wrappers are
// compiled; every host is ASCII or an IP literal, so IDNA must not be used.
@_silgen_name("omnikit_idna")
func unexpectedIDNA(_ input: UnsafePointer<UInt8>, _ length: Int32,
                    _ output: UnsafeMutablePointer<UInt8>, _ capacity: Int32,
                    _ encode: Int32) -> Int32 {
    fatalError("ASCII-only port semantics test unexpectedly reached IDNA")
}

@main
struct URLPortSemanticsHostTest {
    static func main() {
        var checks = 0
        var failures: [String] = []
        func check(_ condition: @autoclosure () -> Bool, _ label: String) {
            checks += 1
            if !condition() { failures.append(label) }
        }

        // Swift Foundation 6.2's URLParseInfo.port is Int(portString)
        // and _SwiftURL.port exposes that value. The provider cannot
        // change what a legacy Foundation URL reports for a stored port.
        // For each fully encoded input, compute the expected lexical and
        // Int values independently, then determine whether the ordinary
        // public legacy object can represent BOTH.
        let ports = [
            "0", "42", "0042", "00000000000000000000000000000000000042",
            "65535", "65536", "2147483646", "2147483647", "2147483648",
            "4294967295", "4294967296", "\(Int.max - 1)", "\(Int.max)",
            "9223372036854775808", "999999999999999999999999999999999999"
        ]
        let roots = ["owner://fixture.invalid", "owner://[::1]", "owner://user:pass@fixture.invalid",
                     "//fixture.invalid", "://fixture.invalid"]
        let tails = [
            ("/a", "/a"), ("/a b", "/a%20b"), ("/a?q=x y", "/a?q=x%20y"),
            ("/a#x y", "/a#x%20y"), ("/a b?q=x y#z a", "/a%20b?q=x%20y#z%20a")
        ]
        var legacyURLMismatches = 0
        var representableURLs = 0
        var representableComponents = 0

        for root in roots {
            for port in ports {
                let intPort = Int(port)
                let authority = root + ":" + port
                for (tail, encodedTail) in tails {
                    let input = authority + tail
                    let expected = authority + encodedTail
                    for encode in [false, true] {
                        let label = "\(input) encode=\(encode)"
                        let parsed = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: encode, allowEmptyScheme: true)
                        if !encode && tail != encodedTail {
                            check(parsed == nil, "strict parser rejects " + label)
                            check(omniURL(input, encode) == nil, "strict URL rejects " + label)
                            if !root.hasPrefix("://") {
                                check(omniURLComponents(input, encode) == nil, "strict components rejects " + label)
                            }
                            continue
                        }
                        check(parsed?.urlString == expected, "lexical parse " + label)
                        check(parsed?.portString.map(String.init) == port, "port spelling " + label)
                        check(parsed?.port == intPort, "numeric parser port " + label)

                        let legacy = URL(string: expected)
                        let actual = omniURL(input, encode)
                        if let legacy, legacy.absoluteString.utf8.elementsEqual(expected.utf8), legacy.port == intPort {
                            representableURLs += 1
                            check(actual?.absoluteString == expected && actual?.port == intPort,
                                  "representable URL " + label)
                        } else {
                            if let legacy, legacy.absoluteString.utf8.elementsEqual(expected.utf8), legacy.port != intPort {
                                legacyURLMismatches += 1
                            }
                            check(actual == nil, "unrepresentable or wrong numeric URL port " + label)
                        }
                        // URLComponents does not opt into an empty scheme:
                        // its grammar and that separate compatibility
                        // behavior have their own regression fixture.
                        if !root.hasPrefix("://") {
                            let legacy = URLComponents(string: expected)
                            let actual = omniURLComponents(input, encode)
                            if let legacy, legacy.string == expected, legacy.port == intPort {
                                representableComponents += 1
                                check(actual?.string == expected && actual?.port == intPort,
                                      "representable components " + label)
                            } else {
                                check(actual == nil, "unrepresentable components port " + label)
                            }
                        }
                    }
                }
            }
        }

        // Independently require ordinary well-formed authorities and port
        // numbers in the range usable by both host representations.
        // No-port lexical behavior and repaired unrelated components stay
        // intact. Corelibs may normalize empty colons differently, so
        // explicit empty-port cases are separately checked for consistency.
        for root in roots {
            for port in [nil, "0", "42", "65535", "2147483647"] as [String?] {
                let authority = root + (port.map { ":" + $0 } ?? "")
                let result = omniURL(authority + "/my notes", true)
                check(result?.absoluteString == authority + "/my%20notes" && result?.port == port.flatMap(Int.init),
                      "ordinary URL authority " + authority)
                if !root.hasPrefix("://") {
                    let components = omniURLComponents(authority + "/my notes", true)
                    check(components?.string == authority + "/my%20notes" && components?.port == port.flatMap(Int.init),
                          "ordinary components authority " + authority)
                }
            }
            let emptyPort = omniURL(root + ":/a", false)
            if let emptyPort {
                check(emptyPort.absoluteString == root + ":/a" && emptyPort.port == nil,
                      "empty port value consistent " + root)
            }
            let repairedEmpty = omniURL(root + ":/a b", true)
            check(repairedEmpty?.absoluteString == root + "/a%20b" && repairedEmpty?.port == nil,
                  "repaired empty port normalization " + root)
        }
        check(representableURLs > 0 && representableComponents > 0, "exercise representable values")
        #if os(Linux)
        // The restored Swift 5.8 corelibs URL accessor actually saturates
        // Int32 on this fixture. Do not silently let an unexercised
        // portability assumption turn this into a vacuous regression test.
        let maxPlusOne = URL(string: "owner://fixture.invalid:2147483648/a")
        check(maxPlusOne?.absoluteString == "owner://fixture.invalid:2147483648/a"
                  && maxPlusOne?.port == Int(Int32.max), "host demonstrates legacy numeric clamp")
        check(legacyURLMismatches > 0, "exercise byte-identical wrong-port cases")
        #endif

        if failures.isEmpty {
            print("PASS: \(checks) URL port semantics checks, wrong-port legacy URLs=\(legacyURLMismatches), representable URLs=\(representableURLs), components=\(representableComponents)")
        } else {
            for failure in failures.prefix(16) { print("FAIL: \(failure)") }
            print("\(failures.count)/\(checks) failed; legacy wrong-port URL cases=\(legacyURLMismatches)")
            exit(1)
        }
    }
}
