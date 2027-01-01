#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public struct ToolbarDefaultItemKind {
    private let rawValue: Int

    private init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let sidebarToggle = ToolbarDefaultItemKind(rawValue: 0)
    public static let title = ToolbarDefaultItemKind(rawValue: 1)
}

public extension View {
    func toolbar(removing defaultItemKind: ToolbarDefaultItemKind?) -> some View {
        self
    }
}
