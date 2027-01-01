import Foundation

// Bundle is thread-safe but predates Sendable in the iOS 16.5 SDK.
public struct ColorResource: Hashable, @unchecked Sendable {
    public let name: String
    public let bundle: Bundle

    public init(name: String, bundle: Bundle) {
        self.name = name
        self.bundle = bundle
    }
}
