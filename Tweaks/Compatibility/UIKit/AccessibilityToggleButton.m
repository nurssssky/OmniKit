#import <UIKit/UIKit.h>

// iOS 16 exposes button state through .selected or accessibilityValue.
// Keep that state separate and use the platform's own button trait bit.
UIAccessibilityTraits UIAccessibilityTraitToggleButton;

__attribute__((constructor))
static void initializeToggleButtonTrait(void) {
    UIAccessibilityTraitToggleButton = UIAccessibilityTraitButton;
}
