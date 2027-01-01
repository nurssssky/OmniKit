#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct IsSelectionEnabledTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

public struct ListSectionSpacingTraitKey: _ViewTraitKey {
    public static var defaultValue: ListSectionSpacing? { nil }
}
