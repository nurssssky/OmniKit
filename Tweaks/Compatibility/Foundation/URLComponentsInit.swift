import Foundation

@_silgen_name("$s10Foundation13URLComponentsV6string25encodingInvalidCharactersACSgSSh_SbtcfC")
public func omniURLComponents(_ input: __shared String, _ encode: Bool) -> URLComponents? {
    guard let parsed = RFC3986Parser.parse(urlString: input, encodingInvalidCharacters: encode),
          var components = URLComponents(string: parsed.urlString) else { return nil }

    // The iOS 16 initializer converts a literal path semicolon to %3B.
    // Restore only the validated path, never lossy credentials or hosts.
    if parsed.path.utf8.contains(0x3b) {
        components.percentEncodedPath = String(parsed.path)
    }
    guard let rendered = components.string, rendered.utf8.elementsEqual(parsed.urlString.utf8),
          parsed.host == nil || components.host != nil || (parsed.host?.utf8.count ?? 0) > 253 else { return nil }
    return components
}
