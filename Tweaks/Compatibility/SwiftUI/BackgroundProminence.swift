import SwiftUI

public struct BackgroundProminence: Hashable, Sendable {
    private let increasedContrast: Bool
    public static let standard = Self(increasedContrast: false)
    public static let increased = Self(increasedContrast: true)
}

private struct ProminenceKey: EnvironmentKey {
    static let defaultValue = BackgroundProminence.standard
}

public extension EnvironmentValues {
    var backgroundProminence: BackgroundProminence {
        get { self[ProminenceKey.self] }
        set { self[ProminenceKey.self] = newValue }
    }
}
