import SwiftUI

public extension AccessibilityTraits {
    // iOS 16 has no toggle role. Expose activation without asserting that
    // the control is selected. Its label and value still describe the state.
    static var isToggle: AccessibilityTraits { .isButton }
}
