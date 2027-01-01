#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, UISceneCaptureState) {
    UISceneCaptureStateUnspecified = -1,
    UISceneCaptureStateInactive = 0,
    UISceneCaptureStateActive = 1
};

@protocol UITraitChangeRegistration <NSObject, NSCopying>
@end

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT UIAction *omnikit_makeUIAction(
    NSString *title,
    NSString *_Nullable subtitle,
    UIImage *_Nullable image,
    UIImage *_Nullable selectedImage,
    UIActionIdentifier _Nullable identifier,
    NSString *_Nullable discoverabilityTitle,
    UIMenuElementAttributes attributes,
    UIMenuElementState state,
    UIActionHandler handler
);
NS_ASSUME_NONNULL_END
