// Test-only synchronous API shape. The actual provider owns scheduling and
// phase state; no SwiftUI animation/renderer implementation is reproduced.
@_exported import Foundation

public struct Animation {
    public let duration: TimeInterval
    public static func linear(duration: TimeInterval) -> Animation { Animation(duration: duration) }
    public func estimatedDuration() -> TimeInterval { duration }
}

public func withAnimation<Result>(_ animation: Animation?, _ body: () throws -> Result) rethrows -> Result {
    try body()
}
