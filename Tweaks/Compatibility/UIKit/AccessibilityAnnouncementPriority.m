#import <UIKit/UIKit.h>

// The legacy queue flag accepts NSNumber, not the SDK 17 NSString priorities.
// Keep the attribute readable without sending a string to that flag. Legacy
// VoiceOver uses its usual interruption policy for these announcements.
NSAttributedStringKey const UIAccessibilitySpeechAttributeAnnouncementPriority =
    @"org.omnikit.accessibility.announcement-priority";
NSString *const UIAccessibilityPriorityHigh = @"org.omnikit.accessibility.priority.high";
NSString *const UIAccessibilityPriorityDefault = @"org.omnikit.accessibility.priority.default";
NSString *const UIAccessibilityPriorityLow = @"org.omnikit.accessibility.priority.low";
