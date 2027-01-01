import SwiftUI
import UIKit

private struct ActiveAppearanceKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

private struct CaptureKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

public extension EnvironmentValues {
    var appearsActive: Bool {
        get { self[ActiveAppearanceKey.self] ?? (scenePhase == .active) }
        set { self[ActiveAppearanceKey.self] = newValue }
    }

    var isSceneCaptured: Bool {
        get { self[CaptureKey.self] ?? UIScreen.main.isCaptured }
        set { self[CaptureKey.self] = newValue }
    }

    var accessibilityPlayAnimatedImages: Bool { !accessibilityReduceMotion }
}
