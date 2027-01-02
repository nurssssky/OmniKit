import Foundation

// A fresh plain JSONDecoder performs its synchronous decode on this thread.
// Carry the separate configuration for that call without putting it into the
// userInfo visible to configured values, nested Decodables, or strategies.
private let configurationContextKey = "OmniKitFoundation.configuredDecode." + UUID().uuidString

private final class ConfigurationContext<T: DecodableWithConfiguration> {
    let type: T.Type
    let configuration: T.DecodingConfiguration

    init(_ type: T.Type, configuration: T.DecodingConfiguration) {
        self.type = type
        self.configuration = configuration
    }
}

private struct ConfiguredBox<T: DecodableWithConfiguration>: Decodable {
    let value: T

    init(from decoder: Decoder) throws {
        guard let context = Thread.current.threadDictionary[configurationContextKey]
                as? ConfigurationContext<T> else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Missing decoding configuration")
            )
        }
        self.value = try context.type.init(from: decoder, configuration: context.configuration)
    }
}

public extension JSONDecoder {
    func omniDecode<T: DecodableWithConfiguration>(
        _ type: T.Type,
        from data: Data,
        configuration: T.DecodingConfiguration
    ) throws -> T {
        let copy = JSONDecoder()
        copy.dateDecodingStrategy = dateDecodingStrategy
        copy.dataDecodingStrategy = dataDecodingStrategy
        copy.nonConformingFloatDecodingStrategy = nonConformingFloatDecodingStrategy
        copy.keyDecodingStrategy = keyDecodingStrategy
        copy.allowsJSON5 = allowsJSON5
        copy.assumesTopLevelDictionary = assumesTopLevelDictionary
        copy.userInfo = userInfo

        // The box preserves an optional nil as a real configuration. The
        // stack also supports a nested call that uses a different value type.
        let contexts = Thread.current.threadDictionary
        let previous = contexts[configurationContextKey]
        contexts[configurationContextKey] = ConfigurationContext(type, configuration: configuration)
        defer {
            if let previous {
                contexts[configurationContextKey] = previous
            } else {
                contexts.removeObject(forKey: configurationContextKey)
            }
        }
        return try copy.decode(ConfiguredBox<T>.self, from: data).value
    }
}
