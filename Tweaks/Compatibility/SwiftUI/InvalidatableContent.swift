import SwiftUI

public extension RedactionReasons {
    // This compatibility marker is separate from the existing placeholder
    // and privacy reasons. It is not a claim about a newer OS's raw value.
    static var invalidated: RedactionReasons {
        RedactionReasons(rawValue: 1 << 20)
    }
}

private struct InvalidationStyleKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var omniInvalidationStyleApplied: Bool {
        get { self[InvalidationStyleKey.self] }
        set { self[InvalidationStyleKey.self] = newValue }
    }
}

private struct InvalidatableContentModifier: ViewModifier {
    @Environment(\.redactionReasons) private var reasons
    @Environment(\.omniInvalidationStyleApplied) private var ancestorStyled
    let enabled: Bool

    func body(content: Content) -> some View {
        // Preserve the native treatment of placeholder, privacy and any
        // other redaction reasons instead of overriding their appearance.
        let shouldStyle = enabled && !ancestorStyled && reasons == .invalidated
        return content
            .opacity(shouldStyle ? 0.55 : 1)
            .environment(\.omniInvalidationStyleApplied, ancestorStyled || shouldStyle)
    }
}

public extension View {
    func invalidatableContent(_ invalidatable: Bool = true) -> some View {
        modifier(InvalidatableContentModifier(enabled: invalidatable))
    }
}
