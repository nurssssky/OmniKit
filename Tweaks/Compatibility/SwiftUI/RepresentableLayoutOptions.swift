import SwiftUI

// SwiftUI 16.1 already supplies the option set. Empty opts into no additional
// layout behavior and leaves sizeThatFits and the intrinsic size in charge.
@available(iOS 16.1, *)
public extension UIViewRepresentable {
    @MainActor
    static func _layoutOptions(_ provider: UIViewType) -> _PlatformViewRepresentableLayoutOptions {
        []
    }
}

@available(iOS 16.1, *)
public extension UIViewControllerRepresentable {
    @MainActor
    static func _layoutOptions(_ provider: UIViewControllerType) -> _PlatformViewRepresentableLayoutOptions {
        []
    }
}
