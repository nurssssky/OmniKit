import Foundation

@_silgen_name("$s10Foundation3URLV6string25encodingInvalidCharactersACSgSSh_SbtcfC")
public func omniURL(_ input: __shared String, _ encode: Bool) -> URL? {
    // Swift Foundation 6.2 exposes URLParseInfo.port (Int(portString)).
    // A legacy URL can round-trip every byte yet clamp large port numbers
    // to Int32.max. Do not return a different numeric authority merely
    // because the serialized string survives. Legacy-clamped values are
    // rejected here rather than rewriting the validated decimal spelling.
    guard let parsed = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: encode, allowEmptyScheme: true),
          let url = URL(string: parsed.urlString),
          url.absoluteString.utf8.elementsEqual(parsed.urlString.utf8),
          url.port == parsed.port else { return nil }
    return url
}
