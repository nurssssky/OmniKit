import SwiftUI

private struct NavigationIndicatorKey: EnvironmentKey {
    static let defaultValue = Visibility.automatic
}

// The public navigationLinkIndicatorVisibility APIs are emitted in the client.
// Their inlined implementations call these accessors by ABI name.
public extension EnvironmentValues {
    var navigationIndicatorVisibility: Visibility {
        get { self[NavigationIndicatorKey.self] }
        set { self[NavigationIndicatorKey.self] = newValue }
    }
}
