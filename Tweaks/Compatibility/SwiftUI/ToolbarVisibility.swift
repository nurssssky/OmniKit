import SwiftUI

public extension View {
    func toolbarVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        modifier(ToolbarVisibilityModifier(visibility: visibility, bars: bars, backgroundOnly: false))
    }
}
