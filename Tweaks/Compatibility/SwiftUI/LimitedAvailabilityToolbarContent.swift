#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

public class LimitedAvailabilityToolbarContentStorageBase {
    public init() {}
}

private final class ErasedToolbarContentStorage<Content: ToolbarContent>: LimitedAvailabilityToolbarContentStorageBase {
    let content: Content

    init(_ content: Content) {
        self.content = content
    }
}

@frozen
public struct LimitedAvailabilityToolbarContent: ToolbarContent, CustomizableToolbarContent {
    public let storage: LimitedAvailabilityToolbarContentStorageBase

    public init<Content: ToolbarContent>(erasing content: Content) {
        self.storage = ErasedToolbarContentStorage(content)
    }

    // Keep the SDK's primitive Body. A conditional conformance (such as
    // Optional<Never>) here would export a witness *pattern* with a nil
    // ToolbarContent slot, unusable by clients importing the table directly.
    public typealias Body = Never
    public var body: Never {
        return preconditionFailure("Primitive toolbar content has no body")
    }

    @_silgen_name("omnikit_makeEmptyToolbar")
    public static func _makeToolbar(content: _GraphValue<Self>, inputs: _ToolbarInputs) -> _ToolbarOutputs

    public static func _makeContent(
        content: _GraphValue<Self>, inputs: _GraphInputs, resolved: inout _ToolbarItemList
    ) {
        // No items to append.
    }
}
