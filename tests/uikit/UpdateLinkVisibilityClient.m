// Owned direct-source fixture. Use its actual local class declaration; do not
// also link the packaged UIUpdateLink implementation. This client drives the
// adapter's shared dispatch method, without depending on display-refresh timing.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "../../Tweaks/Compatibility/UIKit/UpdateLink.m"
#pragma clang diagnostic pop
#include <assert.h>
#include <stdio.h>
#import <objc/runtime.h>

// A real UIWindow provides the view hierarchy. Control its public visibility
// getter deterministically without making a window key or showing app UI.
@interface FixtureVisibilityWindow : UIWindow
@property (nonatomic) BOOL fixtureVisible;
@end
@implementation FixtureVisibilityWindow
- (BOOL)isHidden { return !self.fixtureVisible; }
@end

@interface FixtureTickTarget : NSObject
- (void)tick:(CADisplayLink *)link;
@end
@implementation FixtureTickTarget
- (void)tick:(CADisplayLink *)link { (void)link; }
@end

@interface FixtureActionTarget : NSObject
@property (nonatomic) NSUInteger callbacks;
@property (nonatomic, copy, nullable) void (^observation)(void);
- (void)onUpdate:(UIUpdateLink *)owner info:(UIUpdateInfo *)info;
@end
@implementation FixtureActionTarget
- (void)onUpdate:(UIUpdateLink *)owner info:(UIUpdateInfo *)info {
    assert(owner.currentUpdateInfo == info);
    self.callbacks++;
    if (self.observation) {
        self.observation();
    }
}
@end

// Inspect only our owned direct-source class, never an Apple framework's
// implementation storage. The actual driver uses public CADisplayLink APIs.
static CADisplayLink *ownedDriver(UIUpdateLink *link) {
    Ivar ivar = class_getInstanceVariable(UIUpdateLink.class, "_displayLink");
    assert(ivar != NULL);
    id driver = object_getIvar(link, ivar);
    assert(driver == nil || [driver isKindOfClass:CADisplayLink.class]);
    return driver;
}

// Only inspect the storage in our direct-source implementation, never an
// Apple object's implementation. This also distinguishes a pruned entry
// from one that merely happens to be skipped at callback time.
static NSUInteger ownedActionCount(UIUpdateLink *link) {
    Ivar ivar = class_getInstanceVariable(UIUpdateLink.class, "_actions");
    assert(ivar != NULL);
    NSArray *actions = object_getIvar(link, ivar);
    assert([actions isKindOfClass:NSArray.class]);
    return actions.count;
}

static void verifyExpiredTargets(FixtureVisibilityWindow *window, UIView *view, UIUpdateInfo *info) {
    assert(view.window == window && !window.isHidden);
    UIUpdateLink *targetOnly = [UIUpdateLink updateLinkForView:view];
    __weak FixtureActionTarget *expiredTarget;
    CADisplayLink *expiredDriver;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) FixtureActionTarget *target = [[FixtureActionTarget alloc] init];
        expiredTarget = target;
        [targetOnly addActionWithTarget:target selector:@selector(onUpdate:info:)];
        expiredDriver = ownedDriver(targetOnly);
        assert(expiredDriver != nil && ownedActionCount(targetOnly) == 1);
        [targetOnly _dispatchUpdateInfo:info];
        assert(target.callbacks == 1);
    }
    assert(expiredTarget == nil && targetOnly.isEnabled && ownedDriver(targetOnly) == expiredDriver);
    // The old implementation left this driver's dead entry running even
    // when the associated window was hidden. Exercise the real tick path.
    window.fixtureVisible = NO;
    [targetOnly _handleDisplayLink:expiredDriver];
    assert(targetOnly.isEnabled && ownedDriver(targetOnly) == nil && ownedActionCount(targetOnly) == 0);
    window.fixtureVisible = YES;
    targetOnly.enabled = NO;
    targetOnly.enabled = YES;
    assert(ownedDriver(targetOnly) == nil && targetOnly.isEnabled);
    __block NSUInteger restarted = 0;
    [targetOnly addActionWithHandler:^(id owner, id updateInfo) {
        assert([(UIUpdateLink *)owner currentUpdateInfo] == updateInfo);
        restarted++;
    }];
    assert(ownedDriver(targetOnly) != nil && ownedDriver(targetOnly) != expiredDriver);
    [targetOnly _handleDisplayLink:expiredDriver];
    assert(restarted == 0);
    [targetOnly _dispatchUpdateInfo:info];
    assert(restarted == 1);
    targetOnly.enabled = NO;

    // A target can disappear while the driver is disabled, without any tick
    // to trim it. Reenable should not recreate a driver for that empty action.
    UIUpdateLink *disabledTarget = [UIUpdateLink updateLinkForView:view];
    __weak FixtureActionTarget *expiredWhileDisabled;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) FixtureActionTarget *target = [[FixtureActionTarget alloc] init];
        expiredWhileDisabled = target;
        [disabledTarget addActionWithTarget:target selector:@selector(onUpdate:info:)];
        assert(ownedDriver(disabledTarget) != nil);
        disabledTarget.enabled = NO;
        assert(ownedDriver(disabledTarget) == nil);
    }
    assert(expiredWhileDisabled == nil && ownedActionCount(disabledTarget) == 1);
    disabledTarget.enabled = YES;
    assert(disabledTarget.isEnabled && ownedDriver(disabledTarget) == nil && ownedActionCount(disabledTarget) == 0);
    disabledTarget.enabled = NO;

    // Release a weak target from an earlier live handler in the same update.
    // Add a new handler reentrantly: it belongs to the next snapshot, not this
    // one. A nested update must not overwrite the outer currentUpdateInfo.
    UIUpdateLink *mixed = [UIUpdateLink updateLinkForView:view];
    __block FixtureActionTarget *midTarget = [[FixtureActionTarget alloc] init];
    __weak FixtureActionTarget *midWeak = midTarget;
    __block NSUInteger targetCalls = 0;
    __block NSUInteger mixedCalls = 0;
    __block NSUInteger addedCalls = 0;
    __block BOOL added = NO;
    midTarget.observation = ^{ targetCalls++; };
    [mixed addActionWithHandler:^(id owner, id updateInfo) {
        UIUpdateLink *link = owner;
        mixedCalls++;
        midTarget = nil;
        if (!added) {
            added = YES;
            [link addActionWithHandler:^(id addedOwner, id addedInfo) {
                assert([(UIUpdateLink *)addedOwner currentUpdateInfo] == addedInfo);
                addedCalls++;
            }];
            [link _dispatchUpdateInfo:updateInfo];
            assert(link.currentUpdateInfo == updateInfo);
        }
    }];
    [mixed addActionWithTarget:midTarget selector:@selector(onUpdate:info:)];
    CADisplayLink *mixedDriver = ownedDriver(mixed);
    assert(mixedDriver != nil && ownedActionCount(mixed) == 2);
    [mixed _dispatchUpdateInfo:info];
    assert(midWeak == nil && targetCalls == 0 && mixedCalls == 1 && addedCalls == 0);
    assert(mixed.currentUpdateInfo == nil && ownedActionCount(mixed) == 2 && ownedDriver(mixed) == mixedDriver);
    [mixed _dispatchUpdateInfo:info];
    assert(mixedCalls == 2 && addedCalls == 1 && targetCalls == 0);
    mixed.enabled = NO;

    // Disabling and reenabling inside an action invalidates the old driver.
    // Its remaining snapshot is stale; a fresh driver may run the next batch.
    UIUpdateLink *reset = [UIUpdateLink updateLinkForView:view];
    __block NSUInteger resetFirst = 0;
    __block NSUInteger resetSecond = 0;
    __block BOOL resetOnce = NO;
    [reset addActionWithHandler:^(id owner, id updateInfo) {
        UIUpdateLink *link = owner;
        assert(link.currentUpdateInfo == updateInfo);
        resetFirst++;
        if (!resetOnce) {
            resetOnce = YES;
            link.enabled = NO;
            link.enabled = YES;
        }
    }];
    [reset addActionWithHandler:^(id owner, id updateInfo) {
        assert([(UIUpdateLink *)owner currentUpdateInfo] == updateInfo);
        resetSecond++;
    }];
    CADisplayLink *resetDriver = ownedDriver(reset);
    [reset _dispatchUpdateInfo:info];
    assert(resetFirst == 1 && resetSecond == 0 && reset.currentUpdateInfo == nil);
    assert(reset.isEnabled && ownedDriver(reset) != nil && ownedDriver(reset) != resetDriver);
    [reset _handleDisplayLink:resetDriver];
    assert(resetFirst == 1 && resetSecond == 0);
    [reset _dispatchUpdateInfo:info];
    assert(resetFirst == 2 && resetSecond == 1);
    reset.enabled = NO;
    puts("UIKIT_UPDATE_LINK_EXPIRED_TARGET_PASS hidden=stopped disabled=quiet restart=called mixed=preserved midDispatch=pruned nested=ignored reset=terminal");
}

int main(void) {
    @autoreleasepool {
        FixtureTickTarget *tickTarget = [[FixtureTickTarget alloc] init];
        CADisplayLink *sample = [CADisplayLink displayLinkWithTarget:tickTarget selector:@selector(tick:)];
        assert(sample != nil);
        UIUpdateInfo *info = [[UIUpdateInfo alloc] initWithDisplayLink:sample];
        CAFrameRateRange firstRange = CAFrameRateRangeMake(15, 60, 30);
        CAFrameRateRange secondRange = CAFrameRateRangeMake(30, 60, 60);
        // Compare forwarding with the actual native property's behavior, not
        // with a claim that the display must achieve the requested cadence.
        sample.preferredFrameRateRange = firstRange;
        CAFrameRateRange nativeFirst = sample.preferredFrameRateRange;
        sample.preferredFrameRateRange = secondRange;
        CAFrameRateRange nativeSecond = sample.preferredFrameRateRange;
        [sample invalidate];
        assert(info.modelTime > 0);

        FixtureVisibilityWindow *window = [[FixtureVisibilityWindow alloc] initWithFrame:CGRectMake(0, 0, 200, 200)];
        UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
        UIUpdateLink *link = [UIUpdateLink updateLinkForView:view];
        assert(link.isEnabled && !link.requiresContinuousUpdates && ownedDriver(link) == nil);
        assert(CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, CAFrameRateRangeDefault));
        link.preferredFrameRateRange = firstRange;
        assert(ownedDriver(link) == nil && CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, firstRange));
        UIUpdateLink *empty = [UIUpdateLink updateLinkForView:view];
        empty.enabled = YES;
        assert(empty.isEnabled && ownedDriver(empty) == nil);
        __block NSUInteger callbacks = 0;
        [link addActionWithHandler:^(id owner, id updateInfo) {
            assert([(UIUpdateLink *)owner currentUpdateInfo] == updateInfo);
            callbacks++;
        }];
        // Adding the first action starts the default-enabled link without
        // another setter call, even if its associated view is still detached.
        CADisplayLink *initialDriver = ownedDriver(link);
        assert(initialDriver != nil && CAFrameRateRangeIsEqualToRange(initialDriver.preferredFrameRateRange, nativeFirst));
        [link _dispatchUpdateInfo:info];
        assert(link.isEnabled && callbacks == 0 && link.currentUpdateInfo == nil);

        [window addSubview:view];
        assert(view.window == window && window.isHidden);
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 0 && link.isEnabled);
        window.fixtureVisible = YES;
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 1 && link.currentUpdateInfo == nil);
        link.preferredFrameRateRange = secondRange;
        assert(ownedDriver(link) == initialDriver && CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, secondRange));
        assert(CAFrameRateRangeIsEqualToRange(initialDriver.preferredFrameRateRange, nativeSecond));
        window.fixtureVisible = NO;
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 1 && link.isEnabled);
        window.fixtureVisible = YES;
        [view removeFromSuperview];
        assert(view.window == nil);
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 1 && link.isEnabled);
        [window addSubview:view];
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 2 && link.isEnabled);
        link.enabled = NO;
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 2 && !link.isEnabled && link.currentUpdateInfo == nil && ownedDriver(link) == nil);
        assert(CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, secondRange));
        link.enabled = YES;
        CADisplayLink *reenabledDriver = ownedDriver(link);
        assert(reenabledDriver != nil && reenabledDriver != initialDriver);
        assert(CAFrameRateRangeIsEqualToRange(reenabledDriver.preferredFrameRateRange, nativeSecond));
        // An invalidated previous driver cannot dispatch into the new one.
        [link _handleDisplayLink:initialDriver];
        assert(callbacks == 2 && link.currentUpdateInfo == nil);
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 3 && link.isEnabled);
        link.enabled = NO;
        assert(ownedDriver(link) == nil);

        // Registering while explicitly disabled must not create a driver or
        // forget the caller's intent. Reenable then honors the existing action.
        UIUpdateLink *disabledFirst = [UIUpdateLink updateLinkForView:view];
        disabledFirst.enabled = NO;
        __block NSUInteger disabledCallbacks = 0;
        [disabledFirst addActionWithHandler:^(id owner, id updateInfo) {
            (void)owner; (void)updateInfo;
            disabledCallbacks++;
        }];
        assert(!disabledFirst.isEnabled && ownedDriver(disabledFirst) == nil);
        [disabledFirst _dispatchUpdateInfo:info];
        assert(disabledCallbacks == 0);
        disabledFirst.enabled = YES;
        assert(ownedDriver(disabledFirst) != nil);
        [disabledFirst _dispatchUpdateInfo:info];
        assert(disabledCallbacks == 1);
        disabledFirst.enabled = NO;

        // The convenience factories also begin enabled after registering
        // their one action, for both handlers and live target/selector pairs.
        __block NSUInteger factoryCallbacks = 0;
        UIUpdateLink *handlerFactory = [UIUpdateLink updateLinkForView:view actionHandler:^(id owner, id updateInfo) {
            assert([(UIUpdateLink *)owner currentUpdateInfo] == updateInfo);
            factoryCallbacks++;
        }];
        FixtureActionTarget *actionTarget = [[FixtureActionTarget alloc] init];
        UIUpdateLink *targetFactory = [UIUpdateLink updateLinkForView:view actionTarget:actionTarget selector:@selector(onUpdate:info:)];
        assert(handlerFactory.isEnabled && ownedDriver(handlerFactory) != nil);
        assert(targetFactory.isEnabled && ownedDriver(targetFactory) != nil);
        [handlerFactory _dispatchUpdateInfo:info];
        [targetFactory _dispatchUpdateInfo:info];
        assert(factoryCallbacks == 1 && actionTarget.callbacks == 1);
        handlerFactory.enabled = NO;
        targetFactory.enabled = NO;

        // Creating a driver by default must preserve the weak forwarding
        // target: the active link can still deallocate without explicit stop.
        __weak UIUpdateLink *releasedDefault;
        @autoreleasepool {
            __attribute__((objc_precise_lifetime)) UIUpdateLink *temporary =
                [UIUpdateLink updateLinkForView:view actionHandler:^(id owner, id updateInfo) {
                    (void)owner; (void)updateInfo;
                }];
            releasedDefault = temporary;
            assert(temporary.isEnabled && ownedDriver(temporary) != nil);
        }
        assert(releasedDefault == nil);

        // The view factory does not retain its view. Even an enabled link
        // with no live association must not dispatch actions after reenable.
        __weak UIView *releasedView;
        UIUpdateLink *releasedLink;
        __block NSUInteger releasedCallbacks = 0;
        @autoreleasepool {
            __attribute__((objc_precise_lifetime)) UIView *temporary = [[UIView alloc] init];
            releasedView = temporary;
            releasedLink = [UIUpdateLink updateLinkForView:temporary];
            [releasedLink addActionWithHandler:^(id owner, id updateInfo) {
                (void)owner; (void)updateInfo;
                releasedCallbacks++;
            }];
            assert(releasedView == temporary && releasedLink.isEnabled && ownedDriver(releasedLink) != nil);
        }
        assert(releasedView == nil && releasedLink.isEnabled);
        [releasedLink _dispatchUpdateInfo:info];
        assert(ownedDriver(releasedLink) == nil);
        releasedLink.enabled = NO;
        releasedLink.enabled = YES;
        [releasedLink _dispatchUpdateInfo:info];
        assert(releasedCallbacks == 0 && releasedLink.isEnabled && ownedDriver(releasedLink) == nil);
        releasedLink.enabled = NO;

        // Distinguish the non-view factory from an expired view association.
        // Scene scheduling itself is deliberately unchanged by this patch.
        UIUpdateLink *nonView = [UIUpdateLink updateLinkForWindowScene:nil];
        __block NSUInteger genericCallbacks = 0;
        [nonView addActionWithHandler:^(id owner, id updateInfo) {
            (void)owner; (void)updateInfo;
            genericCallbacks++;
        }];
        assert(nonView.isEnabled && ownedDriver(nonView) != nil);
        [nonView _dispatchUpdateInfo:info];
        assert(genericCallbacks == 1);
        nonView.enabled = NO;

        verifyExpiredTargets(window, view, info);

        // Rechecking between callbacks prevents stale work after an earlier
        // action in the same update detaches its view.
        [window addSubview:view];
        UIUpdateLink *reentrant = [UIUpdateLink updateLinkForView:view];
        __block NSUInteger firstCallbacks = 0;
        __block NSUInteger staleCallbacks = 0;
        [reentrant addActionWithHandler:^(id owner, id updateInfo) {
            (void)owner; (void)updateInfo;
            firstCallbacks++;
            [view removeFromSuperview];
        }];
        [reentrant addActionWithHandler:^(id owner, id updateInfo) {
            (void)owner; (void)updateInfo;
            staleCallbacks++;
        }];
        reentrant.enabled = YES;
        [reentrant _dispatchUpdateInfo:info];
        assert(firstCallbacks == 1 && staleCallbacks == 0 && reentrant.currentUpdateInfo == nil);
        reentrant.enabled = NO;
        puts("UIKIT_UPDATE_LINK_DEFAULT_PASS enabled=default zeroActions=noDriver disabledRegistration=quiet reenabled=called oldDriver=ignored frameRate=forwarded factories=called owner=released");
        puts("UIKIT_UPDATE_LINK_VISIBILITY_PASS detached=quiet hidden=quiet visible=called reattached=called released=quiet generic=called reentrant=stopped");
    }
    return 0;
}
