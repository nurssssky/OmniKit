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
- (BOOL)hasLiveTarget;
@end

@implementation OmniKitUpdateActionEntry
- (BOOL)hasLiveTarget {
    // Test our weak storage directly, without keeping a getter's returned
    // object alive across callbacks in the current run-loop autorelease pool.
    return _target != nil;
}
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
- (void)_dispatchUpdateInfo:(UIUpdateInfo *)info;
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
    __weak UIView *_trackedView;
    BOOL _tracksViewVisibility;
}

- (instancetype)_initInternal {
    self = [super init];
    if (self) {
        _actions = [NSMutableArray array];
        // UIUpdateLink is enabled by default. Defer the legacy display link
        // until there is an action to perform; factories still establish the
        // weak view association before registering actions.
        _enabled = YES;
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
    UIUpdateLink *link = [[UIUpdateLink alloc] _initInternal];
    link->_tracksViewVisibility = YES;
    link->_trackedView = view;
    return link;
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

- (BOOL)_hasLiveActionsAfterPruningExpiredTargets {
    // Preserve this adapter's weak target ownership. A dead target cannot
    // perform an action; its entry must not keep an otherwise idle driver.
    for (NSUInteger index = _actions.count; index > 0; index--) {
        OmniKitUpdateActionEntry *entry = _actions[index - 1];
        if (!entry.handler && ![entry hasLiveTarget]) {
            [_actions removeObjectAtIndex:index - 1];
        }
    }
    return _actions.count > 0;
}

- (void)_stopDriverIfNoLiveActions {
    if (![self _hasLiveActionsAfterPruningExpiredTargets]) {
        [_displayLink invalidate];
        _displayLink = nil;
    }
}

- (void)_ensureDisplayLink {
    // Only an enabled link with at least one live action needs a driver. A
    // released view cannot reattach, so keep its requested enabled value
    // without creating an orphan display link.
    if (!_enabled || _displayLink) {
        return;
    }
    if (![self _hasLiveActionsAfterPruningExpiredTargets] || (_tracksViewVisibility && !_trackedView)) {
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
    [self _ensureDisplayLink];
}

- (void)addActionToPhase:(UIUpdateActionPhase *)phase target:(id)target selector:(SEL)selector {
    OmniKitUpdateActionEntry *entry = [[OmniKitUpdateActionEntry alloc] init];
    entry.phase = phase;
    entry.target = target;
    entry.selector = selector;
    [_actions addObject:entry];
    [self _ensureDisplayLink];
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

- (BOOL)_prepareActionDispatch {
    if (!_enabled) {
        return NO;
    }
    if (!_tracksViewVisibility) {
        return YES;
    }
    UIView *view = _trackedView;
    if (!view) {
        // Unlike a detached live view, a released view can never reattach.
        [_displayLink invalidate];
        _displayLink = nil;
        return NO;
    }
    UIWindow *window = [view isKindOfClass:UIWindow.class] ? (UIWindow *)view : view.window;
    // UIUpdateLink associates view updates with a visible window. Use only
    // public legacy UIKit properties; a live detached/hidden view can later
    // become eligible again without changing the caller's enabled setting.
    return window != nil && !window.isHidden;
}

- (BOOL)_prepareUpdateDispatch {
    // A nested run loop cannot replace an update's currently dispatched info.
    if (!_enabled || _currentInfo) {
        return NO;
    }
    // Prune before the visibility gate: even a hidden or detached live view
    // must not keep polling when all its weak targets have disappeared.
    [self _stopDriverIfNoLiveActions];
    return _actions.count > 0 && [self _prepareActionDispatch];
}

- (void)_dispatchPreparedUpdateInfo:(UIUpdateInfo *)info {
    CADisplayLink *dispatchDriver = _displayLink;
    _currentInfo = info;
    NSArray<OmniKitUpdateActionEntry *> *snapshot = [_actions copy];
    @try {
        for (OmniKitUpdateActionEntry *entry in snapshot) {
            // A handler may detach its view or disable/reenable the link.
            // Its previous invalidated driver must not continue an old batch.
            if (_displayLink != dispatchDriver || ![self _prepareActionDispatch]) {
                break;
            }
            if (entry.handler) {
                entry.handler(self, info);
            } else if (entry.selector) {
                // The preceding handler may have released this weak target.
                id target = entry.target;
                IMP imp = [target methodForSelector:entry.selector];
                if (imp) {
                    void (*fn)(id, SEL, id, id) = (void (*)(id, SEL, id, id))imp;
                    fn(target, entry.selector, self, info);
                }
            }
        }
    } @finally {
        _currentInfo = nil;
        // Prune targets lost during callbacks, not newly registered live
        // actions. Snapshot semantics leave those for the next update.
        [self _stopDriverIfNoLiveActions];
    }
}

- (void)_handleDisplayLink:(CADisplayLink *)link {
    if (!_enabled || link != _displayLink || ![self _prepareUpdateDispatch]) {
        return;
    }
    [self _dispatchPreparedUpdateInfo:[[UIUpdateInfo alloc] initWithDisplayLink:link]];
}

- (void)_dispatchUpdateInfo:(UIUpdateInfo *)info {
    if ([self _prepareUpdateDispatch]) {
        [self _dispatchPreparedUpdateInfo:info];
    }
}

@end
