import SwiftUI

public struct ListSectionSpacing: Sendable {
    private let spacing: CGFloat?
    public static let `default` = Self(spacing: nil)
    public static let compact = Self(spacing: 0)

    public static func custom(_ spacing: CGFloat) -> Self {
        Self(spacing: spacing)
    }
}

private struct SectionSpacingKey: EnvironmentKey {
    static let defaultValue: ListSectionSpacing? = nil
}

public extension EnvironmentValues {
    var listSectionSpacing: ListSectionSpacing? {
        get { self[SectionSpacingKey.self] }
        set { self[SectionSpacingKey.self] = newValue }
    }
}

public extension View {
    func listSectionSpacing(_ spacing: ListSectionSpacing) -> some View {
        modifier(_TraitWritingModifier<ListSectionSpacingTraitKey>(value: spacing))
            .environment(\.listSectionSpacing, spacing)
    }

    func listSectionSpacing(_ spacing: CGFloat) -> some View {
        listSectionSpacing(.custom(spacing))
    }
}
