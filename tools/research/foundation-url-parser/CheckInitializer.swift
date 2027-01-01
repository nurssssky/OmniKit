import Foundation

@_silgen_name("$s10Foundation13URLComponentsV6string25encodingInvalidCharactersACSgSSh_SbtcfC")
func initialize(_ input: __shared String, _ encode: Bool) -> URLComponents?

@main
struct CheckInitializer {
    static func main() {
        let cases: [(String, Bool, String?)] = [
            ("https://example.org/a%20b", false, "https://example.org/a%20b"),
            ("https://example.org/a b", false, nil),
            ("https://example.org/a b", true, "https://example.org/a%20b"),
            ("path/%zz", false, nil),
            ("path/%zz", true, "path/%25zz"),
            ("https://example.org/é?q=a b#c", true, "https://example.org/%C3%A9?q=a%20b#c"),
        ]
        for (input, encode, expected) in cases {
            let value = initialize(input, encode)
            precondition(value?.string == expected, "Failed for \(input), encode=\(encode)")
        }
        print("URLComponents passed \(cases.count) cases")
    }
}
