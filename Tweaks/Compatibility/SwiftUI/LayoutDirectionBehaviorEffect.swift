import SwiftUI

public extension View {
    func layoutDirectionBehavior(_ behavior: LayoutDirectionBehavior) -> some View {
        modifier(_LayoutDirectionBehaviorEffect(behavior: behavior))
    }
}

private struct DirectionalContent: ViewModifier {
    @Environment(\.layoutDirection) var direction
    let behavior: LayoutDirectionBehavior

    func body(content: Content) -> some View {
        content.scaleEffect(x: behavior == .mirrors(in: direction) ? -1 : 1, y: 1)
    }
}

// The SDK inlines construction of the single-field frozen primitive. Keep
// its exact field layout and project a stored value into the iOS 16 graph.
@frozen
public struct _LayoutDirectionBehaviorEffect: ViewModifier, Sendable {
    @frozen
    @usableFromInline
    struct Storage: ViewModifier, Sendable {
        @usableFromInline var behavior: LayoutDirectionBehavior
        @usableFromInline func body(content: Content) -> some View {
            content.modifier(DirectionalContent(behavior: behavior))
        }
    }

    @usableFromInline var storage: Storage
    public var behavior: LayoutDirectionBehavior {
        get { storage.behavior }
        set { storage.behavior = newValue }
    }

    public init(behavior: LayoutDirectionBehavior) {
        storage = Storage(behavior: behavior)
    }

    public typealias Body = Never

    public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        Storage._makeView(modifier: modifier[\.storage], inputs: inputs, body: body)
    }

    public static func _makeViewList(
        modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs {
        Storage._makeViewList(modifier: modifier[\.storage], inputs: inputs, body: body)
    }
}
