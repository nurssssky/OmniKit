import SwiftUI

private struct LabelsVisibilityKey: EnvironmentKey {
    static let defaultValue = Visibility.automatic
}

public extension EnvironmentValues {
    var labelsVisibility: Visibility {
        get { self[LabelsVisibilityKey.self] }
        set { self[LabelsVisibilityKey.self] = newValue }
    }
}

public extension View {
    @ViewBuilder
    func labelsVisibility(_ visibility: Visibility) -> some View {
        if visibility == .hidden {
            labelsHidden().environment(\.labelsVisibility, visibility)
        } else {
            environment(\.labelsVisibility, visibility)
        }
    }
}
