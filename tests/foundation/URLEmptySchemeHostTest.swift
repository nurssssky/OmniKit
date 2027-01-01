import Foundation

// All hosts are ordinary ASCII; the production parser never needs IDNA here.
@_silgen_name("omnikit_idna")
func unexpectedIDNA(_ input: UnsafePointer<UInt8>, _ length: Int32,
                    _ output: UnsafeMutablePointer<UInt8>, _ capacity: Int32,
                    _ encode: Int32) -> Int32 {
    fatalError("ASCII-only test unexpectedly used IDNA")
}

@main
struct URLEmptySchemeHostTest {
    static func main() {
        var failures: [String] = []
        func check(_ condition: @autoclosure () -> Bool, _ label: String) {
            if !condition() { failures.append(label) }
        }

        // Swift Foundation swift-6.2-RELEASE, URL_Swift.swift: URL requests
        // allowEmptyScheme. URLComponents.swift deliberately does not.
        for value in [":", ":memory:", "://fixture.invalid/notes"] {
            for encode in [false, true] {
                let url = omniURL(value, encode)
                check(url?.absoluteString == value && url?.scheme == "", "clean URL: " + value)
            }
        }
        let root = "://fixture.invalid"
        for (tail, expectedTail) in [("/my notes", "/my%20notes"),
                                     ("/my notes?q=x y#z a", "/my%20notes?q=x%20y#z%20a"),
                                     ("/p?q=x y", "/p?q=x%20y"), ("/p#x y", "/p#x%20y")] {
            let input = root + tail
            check(omniURL(input, false) == nil, "strict must not encode: " + input)
            let url = omniURL(input, true)
            check(url?.absoluteString == root + expectedTail, "serialized URL: " + input)
            check(url?.scheme == "" && url?.host == "fixture.invalid", "authority: " + input)
            check(url?.path == String(tail.prefix { $0 != "?" && $0 != "#" }), "path: " + input)
        }

        let withPort = omniURL("://fixture.invalid:42/my notes", true)
        check(withPort?.port == 42 && withPort?.host == "fixture.invalid", "port")
        check(withPort?.absoluteString == "://fixture.invalid:42/my%20notes", "port serialization")
        check(omniURL(":opaque value", true)?.absoluteString == ":opaque%20value", "opaque")
        check(omniURL(":opaque value", true)?.scheme == "", "opaque scheme")
        for encode in [false, true] {
            check(omniURL("1bad:opaque", encode) == nil, "invalid named scheme")
            check(omniURL("://fixture.invalid:bad/notes", encode) == nil, "invalid port")
            let relative = omniURL("file@owner:path/note", encode)
            check(relative?.scheme == nil && relative?.path == "file@owner:path/note", "relative path")
        }
        check(omniURL("named://fixture.invalid/my notes", true)?.scheme == "named", "named scheme")
        check(omniURL("plain notes", true)?.scheme == nil, "ordinary relative path")

        let components = omniURLComponents(root + "/my notes", true)
        check(components?.string == "%3A//fixture.invalid/my%20notes", "component serialization")
        check(components?.scheme == nil && components?.host == nil, "component path-only interpretation")

        if failures.isEmpty {
            print("URL_EMPTY_SCHEME_HOST_PASS: explicit scheme/authority preserved; components unchanged")
        } else {
            for failure in failures { print("FAIL: " + failure) }
            exit(1)
        }
    }
}
