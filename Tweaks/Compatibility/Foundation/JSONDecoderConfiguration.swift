import Foundation

private let decodingConfigurationKey = CodingUserInfoKey(
    rawValue: "com.nurssssky.omnikit.jsonDecoder.decodingConfiguration"
)!

private struct ConfiguredBox<T: DecodableWithConfiguration>: Decodable {
    let value: T

    init(from decoder: Decoder) throws {
        guard let configuration = decoder.userInfo[decodingConfigurationKey] as? T.DecodingConfiguration else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Missing decoding configuration")
            )
        }
        self.value = try T(from: decoder, configuration: configuration)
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
        var info = userInfo
        info[decodingConfigurationKey] = configuration
        copy.userInfo = info
        return try copy.decode(ConfiguredBox<T>.self, from: data).value
    }
}
