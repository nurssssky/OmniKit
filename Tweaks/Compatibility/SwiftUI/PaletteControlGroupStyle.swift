import SwiftUI

public struct PaletteControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) { configuration.content }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .accessibilityElement(children: .contain)
    }
}
