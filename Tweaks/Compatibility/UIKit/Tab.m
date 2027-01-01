#import <UIKit/UIKit.h>

typedef UIViewController *_Nonnull (^OmniKitTabViewControllerProvider)(id tab);

@interface UITab : NSObject <UIAccessibilityIdentification>
@property (nonatomic, strong, readonly) NSString *identifier;
@property (nonatomic, assign, getter=isEnabled) BOOL enabled;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong, nullable) UIImage *image;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *badgeValue;
@property (nonatomic, assign) NSInteger preferredPlacement;
@property (nonatomic, strong, nullable) id userInfo;
@property (nonatomic, weak, nullable, readonly) id parent;
@property (nonatomic, strong, nullable, readonly) UITabBarController *tabBarController;
@property (nonatomic, strong, nullable, readonly) UIViewController *viewController;
@property (nonatomic, strong, nullable, readonly) id managingTabGroup;
@property (nonatomic, assign, getter=isHidden) BOOL hidden;
@property (nonatomic, assign, getter=isHiddenByDefault) BOOL hiddenByDefault;
@property (nonatomic, assign) BOOL allowsHiding;
@property (nonatomic, assign, readonly) BOOL hasVisiblePlacement;
@property (nonatomic, copy, nullable) NSString *accessibilityIdentifier;

- (instancetype)initWithTitle:(NSString *)title
                        image:(nullable UIImage *)image
                   identifier:(NSString *)identifier
       viewControllerProvider:(nullable OmniKitTabViewControllerProvider)viewControllerProvider NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

@implementation UITab {
    OmniKitTabViewControllerProvider _viewControllerProvider;
    UIViewController *_resolvedViewController;
}

@synthesize accessibilityIdentifier = _accessibilityIdentifier;

- (instancetype)initWithTitle:(NSString *)title
                        image:(nullable UIImage *)image
                   identifier:(NSString *)identifier
       viewControllerProvider:(nullable OmniKitTabViewControllerProvider)viewControllerProvider {
    self = [super init];
    if (self) {
        _title = [title copy];
        _image = image;
        _identifier = identifier;
        _enabled = YES;
        _preferredPlacement = 0;
        _viewControllerProvider = [viewControllerProvider copy];
    }
    return self;
}

- (nullable UIViewController *)viewController {
    if (!_resolvedViewController && _viewControllerProvider) {
        _resolvedViewController = _viewControllerProvider(self);
    }
    return _resolvedViewController;
}

- (BOOL)hasVisiblePlacement {
    return !_hidden;
}

@end
