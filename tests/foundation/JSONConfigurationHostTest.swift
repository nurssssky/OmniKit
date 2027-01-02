import Foundation
import Dispatch

#if os(Linux)
// Corelibs Foundation 5.8 has no Darwin JSON5 options. On Linux, observe
// option forwarding separately from the real, plain-JSON configured decode.
private final class DictionaryOptionTrace {
    static let key = "omnikit.tests.JSONConfigurationHostTest.dictionaryOptionTrace"
    let source: JSONDecoder
    let value: Bool
    var sourceReads = 0
    var writes: [(ObjectIdentifier, Bool)] = []

    init(source: JSONDecoder, value: Bool) {
        self.source = source
        self.value = value
    }
}
extension JSONDecoder {
    var allowsJSON5: Bool {
        get { false }
        set { precondition(!newValue) }
    }

    var assumesTopLevelDictionary: Bool {
        get {
            guard let trace = Thread.current.threadDictionary[DictionaryOptionTrace.key] as? DictionaryOptionTrace,
                  self === trace.source else { return false }
            trace.sourceReads += 1
            return trace.value
        }
        set {
            guard let trace = Thread.current.threadDictionary[DictionaryOptionTrace.key] as? DictionaryOptionTrace else { return }
            trace.writes.append((ObjectIdentifier(self), newValue))
        }
    }
}
#endif

private let collision = CodingUserInfoKey(rawValue: "com.nurssssky.omnikit.jsonDecoder.decodingConfiguration")!
private let ordinary = CodingUserInfoKey(rawValue: "example.owner.userinfo")!
private let payload = Data(#"{"input_value":21,"stamp":42,"bytes":"AAEC","number":"INF"}"#.utf8)

private struct Mismatch: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

private func check(_ condition: Bool, _ label: String) throws {
    if !condition { throw Mismatch(label) }
}

private func observe(_ info: [CodingUserInfoKey: Any]) -> [String: String] {
    info.reduce(into: [:]) { $0[$1.key.rawValue] = $1.value as? String ?? "NOT_CALLER_TEXT" }
}

private struct Nested: Decodable {
    let info: [String: String]
    let value: Int

    init(from decoder: Decoder) throws {
        info = observe(decoder.userInfo)
        value = try decoder.singleValueContainer().decode(Int.self)
    }
}

private struct Settings {
    let tag: String
    let info: [String: String]
    let reenter: (() throws -> Void)?

    init(_ tag: String, _ decoder: JSONDecoder, _ reenter: (() throws -> Void)? = nil) {
        self.tag = tag
        self.info = observe(decoder.userInfo)
        self.reenter = reenter
    }
}

private struct Probe: DecodableWithConfiguration {
    let tag: String
    enum Keys: String, CodingKey { case inputValue, stamp, bytes, number }

    init(from decoder: Decoder, configuration: Settings) throws {
        tag = configuration.tag
        try check(observe(decoder.userInfo) == configuration.info, "top-level userInfo: \(observe(decoder.userInfo))")
        let values = try decoder.container(keyedBy: Keys.self)
        let nested = try values.decode(Nested.self, forKey: .inputValue)
        try check(nested.info == configuration.info && nested.value == 21, "nested userInfo or key strategy")
        try configuration.reenter?()
        let date = try values.decode(Date.self, forKey: .stamp)
        let bytes = try values.decode(Data.self, forKey: .bytes)
        let number = try values.decode(Double.self, forKey: .number)
        try check(date.timeIntervalSince1970 == 42 && bytes == Data([0, 1, 2]) && number == .infinity,
                  "date/data/float strategies")
        try check(observe(decoder.userInfo) == configuration.info, "userInfo changed after nested configured decode")
    }
}

private struct FactorProbe: DecodableWithConfiguration {
    let factor: Int
    enum Keys: String, CodingKey { case factor }

    init(from decoder: Decoder, configuration: Int) throws {
        factor = try decoder.container(keyedBy: Keys.self).decode(Int.self, forKey: .factor) + configuration
    }
}

private struct OptionalProbe: DecodableWithConfiguration {
    let value: Int?
    init(from decoder: Decoder, configuration: Int?) throws {
        try check(decoder.userInfo.isEmpty, "nonempty userInfo with optional configuration")
        value = configuration
    }
}

private final class Token {}

private class BaseProbe: DecodableWithConfiguration {
    let value: Int

    required init(from decoder: Decoder, configuration: Int) throws {
        value = try decoder.singleValueContainer().decode(Int.self) + configuration
    }
}

private final class ChildProbe: BaseProbe {}

private struct Failing: DecodableWithConfiguration {
    init(from decoder: Decoder, configuration: Token) throws { throw Mismatch("expected configured failure") }
}

private func configured(_ info: [CodingUserInfoKey: Any]) -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.userInfo = info
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    decoder.dataDecodingStrategy = .base64
    decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "INF", negativeInfinity: "-INF", nan: "NaN")
    let expected = observe(info)
    decoder.dateDecodingStrategy = .custom { raw in
        try check(observe(raw.userInfo) == expected, "custom Date strategy userInfo")
        return try Date(timeIntervalSince1970: raw.singleValueContainer().decode(Double.self))
    }
    return decoder
}

@main
private struct JSONConfigurationHostTest {
    static func main() {
        var errors: [String] = []
        func test(_ name: String, _ block: () throws -> Void) {
            do { try block() } catch { errors.append("\(name): \(error)") }
        }
        test("top-level dictionary option") {
            let decoder = JSONDecoder()
            #if os(Linux)
            let storage = Thread.current.threadDictionary
            defer { storage.removeObject(forKey: DictionaryOptionTrace.key) }
            for value in [true, false] {
                let trace = DictionaryOptionTrace(source: decoder, value: value)
                storage[DictionaryOptionTrace.key] = trace
                let decoded = try decoder.omniDecode(FactorProbe.self, from: Data(#"{"factor":10}"#.utf8), configuration: 2)
                try check(decoded.factor == 12 && trace.sourceReads == 1 && trace.writes.count == 1 &&
                          trace.writes[0].0 != ObjectIdentifier(decoder) && trace.writes[0].1 == value,
                          "fresh decoder did not receive assumesTopLevelDictionary=\(value)")
            }
            #else
            // Exercise the real flag and parser on Darwin, including the
            // rejection control. Linux tests only the option transfer above.
            decoder.allowsJSON5 = true
            let bare = Data("factor: 10".utf8)
            do {
                _ = try decoder.omniDecode(FactorProbe.self, from: bare, configuration: 2)
                throw Mismatch("unbraced dictionary accepted with the flag off")
            } catch is DecodingError {}
            decoder.assumesTopLevelDictionary = true
            for body in [bare, Data("{factor: 10}".utf8)] {
                let decoded = try decoder.omniDecode(FactorProbe.self, from: body, configuration: 2)
                try check(decoded.factor == 12, "configured JSON5 dictionary was not decoded")
            }
            #endif
        }
        test("caller userInfo") {
            for info in [[:], [ordinary: "ordinary"], [collision: "caller", ordinary: "also caller"]] as [[CodingUserInfoKey: Any]] {
                let decoder = configured(info)
                let value = try decoder.omniDecode(Probe.self, from: payload, configuration: Settings("outer", decoder))
                try check(value.tag == "outer" && observe(decoder.userInfo) == observe(info), "caller decoder changed")
            }
        }
        test("subclass metatype") {
            let selected: BaseProbe.Type = ChildProbe.self
            let result = try JSONDecoder().omniDecode(selected, from: Data("4".utf8), configuration: 3)
            try check(type(of: result) == ChildProbe.self && result.value == 7,
                      "configured decoder constructed \(type(of: result)) instead of the selected subclass")
        }
        test("reentrant decode") {
            let decoder = configured([collision: "visible"])
            let settings = Settings("outer", decoder) {
                let nested = try decoder.omniDecode(Probe.self, from: payload, configuration: Settings("inner", decoder))
                try check(nested.tag == "inner", "wrong nested configuration")
                let plain = JSONDecoder(), null = Data("null".utf8)
                let none = try plain.omniDecode(OptionalProbe.self, from: null, configuration: nil)
                let some = try plain.omniDecode(OptionalProbe.self, from: null, configuration: 17)
                try check(none.value == nil && some.value == 17, "generic optional configuration")
                do {
                    _ = try decoder.omniDecode(Failing.self, from: payload, configuration: Token())
                    throw Mismatch("didn't throw")
                } catch let error as Mismatch {
                    try check(error.description == "expected configured failure", "unexpected nested error")
                }
            }
            let value = try decoder.omniDecode(Probe.self, from: payload, configuration: settings)
            try check(value.tag == "outer", "outer tag overwritten")
        }
        test("throw cleanup") {
            let decoder = JSONDecoder()
            let dictionary = Thread.current.threadDictionary
            let saved = Set(dictionary.allKeys.compactMap { $0 as? String })
            weak var observed: Token?
            do {
                let token = Token()
                observed = token
                do { _ = try decoder.omniDecode(Failing.self, from: payload, configuration: token) }
                catch let error as Mismatch { try check(error.description == "expected configured failure", "error propagation") }
            }
            try check(observed == nil, "configuration retained after throw")
            do {
                let token = Token()
                observed = token
                do {
                    _ = try decoder.omniDecode(Failing.self, from: Data("[".utf8), configuration: token)
                    throw Mismatch("malformed JSON accepted")
                } catch is DecodingError {}
            }
            try check(observed == nil && Set(dictionary.allKeys.compactMap { $0 as? String }) == saved,
                      "failed parse retained context")
        }
        test("concurrent calls") {
            let group = DispatchGroup(), lock = NSLock()
            var failures: [String] = []
            for index in 0..<32 {
                group.enter()
                DispatchQueue.global().async {
                    defer { group.leave() }
                    let tag = String(index), decoder = configured([collision: String(index), ordinary: String(index)])
                    do {
                        let result = try decoder.omniDecode(Probe.self, from: payload, configuration: Settings(tag, decoder))
                        try check(result.tag == tag, "concurrent configurations crossed calls")
                    } catch {
                        lock.lock()
                        failures.append(String(describing: error))
                        lock.unlock()
                    }
                }
            }
            guard group.wait(timeout: .now() + 20) == .success else { throw Mismatch("parallel decode timeout") }
            try check(failures.isEmpty, "concurrent mismatch: \(failures.first ?? "none")")
        }
        guard errors.isEmpty else {
            errors.forEach { print("JSON_CONFIG_HOST_FAIL: \($0)") }
            exit(1)
        }
        print("JSON_CONFIG_HOST_PASS collision=preserved empty=unchanged nested=isolated strategies=preserved optional=nil,some cleanup=throw,parse concurrent=32 metatype=preserved")
    }
}
