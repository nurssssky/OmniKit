#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

@interface UIUpdateActionPhase : NSObject
@property (class, nonatomic, readonly) UIUpdateActionPhase *beforeCADisplayLinkDispatch;
@end

@interface UIUpdateInfo : NSObject
@property (nonatomic, readonly) NSTimeInterval modelTime;
@property (nonatomic, readonly) NSTimeInterval completionDeadlineTime;
@property (nonatomic, readonly) NSTimeInterval estimatedPresentationTime;
@property (nonatomic, readonly, getter=isImmediatePresentationExpected) BOOL immediatePresentationExpected;
@property (nonatomic, readonly, getter=isLowLatencyEventDispatchConfirmed) BOOL lowLatencyEventDispatchConfirmed;
@property (nonatomic, readonly, getter=isPerformingLowLatencyPhases) BOOL performingLowLatencyPhases;
- (instancetype)initWithDisplayLink:(CADisplayLink *)link;
@end

@implementation UIUpdateInfo

- (instancetype)initWithDisplayLink:(CADisplayLink *)link {
    self = [super init];
    if (self) {
        _modelTime = link.timestamp > 0 ? link.timestamp : CACurrentMediaTime();
        NSTimeInterval target = link.targetTimestamp > _modelTime ? link.targetTimestamp : (_modelTime + 1.0 / 60.0);
        _completionDeadlineTime = target;
        _estimatedPresentationTime = target;
        _immediatePresentationExpected = NO;
        _lowLatencyEventDispatchConfirmed = NO;
        _performingLowLatencyPhases = NO;
    }
    return self;
}

@end

typedef void (^OmniKitUpdateLinkHandler)(id updateLink, id updateInfo);

@interface OmniKitUpdateActionEntry : NSObject
@property (nonatomic, strong) UIUpdateActionPhase *phase;
@property (nonatomic, copy, nullable) OmniKitUpdateLinkHandler handler;
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, assign, nullable) SEL selector;
@end

@implementation OmniKitUpdateActionEntry
@end

@interface UIUpdateLink : NSObject
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic) BOOL requiresContinuousUpdates;
@property (nonatomic) BOOL wantsLowLatencyEventDispatch;
@property (nonatomic) BOOL wantsImmediatePresentation;
@property (nonatomic) CAFrameRateRange preferredFrameRateRange;

+ (UIUpdateLink *)updateLinkForWindowScene:(UIWindowScene *)windowScene;
+ (UIUpdateLink *)updateLinkForView:(UIView *)view;
+ (UIUpdateLink *)updateLinkForWindowScene:(UIWindowScene *)windowScene actionHandler:(OmniKitUpdateLinkHandler)handler;
+ (UIUpdateLink *)updateLinkForWindowScene:(UIWindowScene *)windowScene actionTarget:(id)target selector:(SEL)selector;
+ (UIUpdateLink *)updateLinkForView:(UIView *)view actionHandler:(OmniKitUpdateLinkHandler)handler;
+ (UIUpdateLink *)updateLinkForView:(UIView *)view actionTarget:(id)target selector:(SEL)selector;
- (void)addActionToPhase:(UIUpdateActionPhase *)phase handler:(OmniKitUpdateLinkHandler)handler;
- (void)addActionToPhase:(UIUpdateActionPhase *)phase target:(id)target selector:(SEL)selector;
- (void)addActionWithHandler:(OmniKitUpdateLinkHandler)handler;
- (void)addActionWithTarget:(id)target selector:(SEL)selector;
- (nullable id)currentUpdateInfo;
- (void)_handleDisplayLink:(CADisplayLink *)link;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

// The run loop retains CADisplayLink, and CADisplayLink retains its target.
// The owner must be able to deallocate even with a running display link.
@interface OmniKitUpdateLinkTarget : NSObject
@property (nonatomic, weak) UIUpdateLink *owner;
@end

@implementation OmniKitUpdateLinkTarget
- (void)tick:(CADisplayLink *)link {
    [self.owner _handleDisplayLink:link];
}
@end

@implementation UIUpdateLink {
    CADisplayLink *_displayLink;
    NSMutableArray<OmniKitUpdateActionEntry *> *_actions;
    UIUpdateInfo *_currentInfo;
}

- (instancetype)_initInternal {
    self = [super init];
    if (self) {
        _actions = [NSMutableArray array];
        _preferredFrameRateRange = CAFrameRateRangeDefault;
    }
    return self;
}

- (void)dealloc {
    [_displayLink invalidate];
}

+ (UIUpdateLink *)updateLinkForWindowScene:(UIWindowScene *)windowScene {
    (void)windowScene;
    return [[UIUpdateLink alloc] _initInternal];
}

+ (UIUpdateLink *)updateLinkForView:(UIView *)view {
    (void)view;
    return [[UIUpdateLink alloc] _initInternal];
}

+ (UIUpdateLink *)updateLinkForWindowScene:(UIWindowScene *)windowScene actionHandler:(OmniKitUpdateLinkHandler)handler {
    UIUpdateLink *link = [self updateLinkForWindowScene:windowScene];
    [link addActionWithHandler:handler];
    return link;
}

+ (UIUpdateLink *)updateLinkForWindowScene:(UIWindowScene *)windowScene actionTarget:(id)target selector:(SEL)selector {
    UIUpdateLink *link = [self updateLinkForWindowScene:windowScene];
    [link addActionWithTarget:target selector:selector];
    return link;
}

+ (UIUpdateLink *)updateLinkForView:(UIView *)view actionHandler:(OmniKitUpdateLinkHandler)handler {
    UIUpdateLink *link = [self updateLinkForView:view];
    [link addActionWithHandler:handler];
    return link;
}

+ (UIUpdateLink *)updateLinkForView:(UIView *)view actionTarget:(id)target selector:(SEL)selector {
    UIUpdateLink *link = [self updateLinkForView:view];
    [link addActionWithTarget:target selector:selector];
    return link;
}

- (void)_ensureDisplayLink {
    if (_displayLink) {
        return;
    }
    OmniKitUpdateLinkTarget *target = [[OmniKitUpdateLinkTarget alloc] init];
    target.owner = self;
    _displayLink = [CADisplayLink displayLinkWithTarget:target selector:@selector(tick:)];
    _displayLink.preferredFrameRateRange = _preferredFrameRateRange;
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)setEnabled:(BOOL)enabled {
    _enabled = enabled;
    if (enabled) {
        [self _ensureDisplayLink];
    } else {
        [_displayLink invalidate];
        _displayLink = nil;
    }
}

- (void)setPreferredFrameRateRange:(CAFrameRateRange)preferredFrameRateRange {
    _preferredFrameRateRange = preferredFrameRateRange;
    _displayLink.preferredFrameRateRange = preferredFrameRateRange;
}

- (void)addActionToPhase:(UIUpdateActionPhase *)phase handler:(OmniKitUpdateLinkHandler)handler {
    OmniKitUpdateActionEntry *entry = [[OmniKitUpdateActionEntry alloc] init];
    entry.phase = phase;
    entry.handler = handler;
    [_actions addObject:entry];
}

- (void)addActionToPhase:(UIUpdateActionPhase *)phase target:(id)target selector:(SEL)selector {
    OmniKitUpdateActionEntry *entry = [[OmniKitUpdateActionEntry alloc] init];
    entry.phase = phase;
    entry.target = target;
    entry.selector = selector;
    [_actions addObject:entry];
}

- (void)addActionWithHandler:(OmniKitUpdateLinkHandler)handler {
    [self addActionToPhase:UIUpdateActionPhase.beforeCADisplayLinkDispatch handler:handler];
}

- (void)addActionWithTarget:(id)target selector:(SEL)selector {
    [self addActionToPhase:UIUpdateActionPhase.beforeCADisplayLinkDispatch target:target selector:selector];
}

- (nullable id)currentUpdateInfo {
    return _currentInfo;
}

- (void)_handleDisplayLink:(CADisplayLink *)link {
    if (!_enabled || link != _displayLink) {
        return;
    }
    UIUpdateInfo *info = [[UIUpdateInfo alloc] initWithDisplayLink:link];
    _currentInfo = info;
    NSArray<OmniKitUpdateActionEntry *> *snapshot = [_actions copy];
    for (OmniKitUpdateActionEntry *entry in snapshot) {
        if (entry.handler) {
            entry.handler(self, info);
        } else if (entry.selector) {
            id target = entry.target;
            IMP imp = [target methodForSelector:entry.selector];
            if (imp) {
                void (*fn)(id, SEL, id, id) = (void (*)(id, SEL, id, id))imp;
                fn(target, entry.selector, self, info);
            }
        }
    }
    _currentInfo = nil;
}

@end
