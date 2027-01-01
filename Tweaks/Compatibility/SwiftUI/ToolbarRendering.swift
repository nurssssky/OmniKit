import SwiftUI

// _GraphValue and _ToolbarInputs have opaque storage. Compile the renderer
// as an SDK client, separate from the same-module conformance. This projection
// has the same single strong reference as LimitedAvailabilityToolbarContent.
@frozen
public struct OmniKitEmptyToolbar: CustomizableToolbarContent {
    public let storage: AnyObject
    public var body: Never? { return nil }
}

@_silgen_name("omnikit_makeEmptyToolbar")
public func makeEmptyToolbar(content: _GraphValue<OmniKitEmptyToolbar>, inputs: _ToolbarInputs) -> _ToolbarOutputs {
    // Match the pre-17.5 branch of ToolbarContentBuilder.buildLimitedAvailability.
    OmniKitEmptyToolbar._makeToolbar(content: content, inputs: inputs)
}
