#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct ToolbarTitleDisplayMode: Hashable, Sendable {
    fileprivate enum Kind: Int, Hashable, Sendable {
        case automatic = 0
        case large = 1
        case inlineLarge = 2
        case inline = 3
    }

    fileprivate let kind: Kind

    public static var automatic: ToolbarTitleDisplayMode {
        ToolbarTitleDisplayMode(kind: .automatic)
    }

    public static var large: ToolbarTitleDisplayMode {
        ToolbarTitleDisplayMode(kind: .large)
    }

    public static var inlineLarge: ToolbarTitleDisplayMode {
        ToolbarTitleDisplayMode(kind: .inlineLarge)
    }

    public static var inline: ToolbarTitleDisplayMode {
        ToolbarTitleDisplayMode(kind: .inline)
    }

    fileprivate var legacyMode: NavigationBarItem.TitleDisplayMode {
        switch kind {
        case .automatic:
            return .automatic
        case .large, .inlineLarge:
            return .large
        case .inline:
            return .inline
        }
    }
}

public extension View {
    func toolbarTitleDisplayMode(_ mode: ToolbarTitleDisplayMode) -> some View {
        navigationBarTitleDisplayMode(mode.legacyMode)
    }
}
