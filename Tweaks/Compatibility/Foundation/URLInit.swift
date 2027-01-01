import Foundation

@_silgen_name("$s10Foundation3URLV6string25encodingInvalidCharactersACSgSSh_SbtcfC")
public func omniURL(_ input: __shared String, _ encode: Bool) -> URL? {
    guard let parsed = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: encode, allowEmptyScheme: true),
          let url = URL(string: parsed.urlString),
          url.absoluteString.utf8.elementsEqual(parsed.urlString.utf8) else { return nil }
    return url
}
