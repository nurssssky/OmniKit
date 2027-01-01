// Owned direct-source diagnostic for a command-line UIKit context without
// a UIWindowScene. Never create a window, fake visibility, or use a nil
// scene factory. All view associations are genuinely detached UIViews.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "../../Tweaks/Compatibility/UIKit/UpdateLink.m"
#pragma clang diagnostic pop
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

@interface DetachedTickTarget : NSObject
- (void)tick:(CADisplayLink *)link;
@end
@implementation DetachedTickTarget
- (void)tick:(CADisplayLink *)link { (void)link; }
@end

@interface DetachedActionTarget : NSObject
@property (nonatomic) NSUInteger calls;
- (void)onUpdate:(UIUpdateLink *)owner info:(UIUpdateInfo *)info;
@end
@implementation DetachedActionTarget
- (void)onUpdate:(UIUpdateLink *)owner info:(UIUpdateInfo *)info {
    (void)owner; (void)info;
    self.calls++;
}
@end

static void checkpoint(const char *message) {
    puts(message);
    fflush(stdout);
}

// Test-only reflection of the direct-source adapter's own storage, never of
// Apple framework implementation ivars. Driver properties are public APIs.
static CADisplayLink *ownedDriver(UIUpdateLink *link) {
    Ivar ivar = class_getInstanceVariable(UIUpdateLink.class, "_displayLink");
    assert(ivar != NULL);
    id driver = object_getIvar(link, ivar);
    assert(driver == nil || [driver isKindOfClass:CADisplayLink.class]);
    return driver;
}

static NSUInteger ownedActionCount(UIUpdateLink *link) {
    Ivar ivar = class_getInstanceVariable(UIUpdateLink.class, "_actions");
    assert(ivar != NULL);
    NSArray *actions = object_getIvar(link, ivar);
    assert([actions isKindOfClass:NSArray.class]);
    return actions.count;
}

static UIView *detachedView(void) {
    UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
    assert(view != nil && view.window == nil && view.superview == nil);
    return view;
}

static void verifyLifecycle(void) {
    UIView *view = detachedView();
    UIUpdateLink *link = [UIUpdateLink updateLinkForView:view];
    assert(link.isEnabled && !link.requiresContinuousUpdates);
    assert(ownedDriver(link) == nil && ownedActionCount(link) == 0);
    assert(CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, CAFrameRateRangeDefault));
    link.enabled = YES;
    assert(ownedDriver(link) == nil);
    checkpoint("UIKIT_UPDATE_DETACHED_DEFAULT_PASS enabled=true zeroActions=noDriver window=nil");

    // Obtain the native property's own normalization of two requested hints;
    // this sample is never attached to a run loop, window, or scene.
    DetachedTickTarget *tickTarget = [[DetachedTickTarget alloc] init];
    CADisplayLink *sample = [CADisplayLink displayLinkWithTarget:tickTarget selector:@selector(tick:)];
    assert(sample != nil);
    CAFrameRateRange first = CAFrameRateRangeMake(15, 60, 30);
    CAFrameRateRange second = CAFrameRateRangeMake(30, 60, 60);
    sample.preferredFrameRateRange = first;
    CAFrameRateRange nativeFirst = sample.preferredFrameRateRange;
    sample.preferredFrameRateRange = second;
    CAFrameRateRange nativeSecond = sample.preferredFrameRateRange;
    [sample invalidate];
    checkpoint("UIKIT_UPDATE_DETACHED_NATIVE_DRIVER_PASS sample=created range=read");

    link.preferredFrameRateRange = first;
    assert(CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, first) && ownedDriver(link) == nil);
    __block NSUInteger callbacks = 0;
    [link addActionWithHandler:^(id owner, id info) {
        (void)owner; (void)info;
        callbacks++;
    }];
    CADisplayLink *firstDriver = ownedDriver(link);
    assert(firstDriver != nil && ownedActionCount(link) == 1);
    assert(CAFrameRateRangeIsEqualToRange(firstDriver.preferredFrameRateRange, nativeFirst));
    // This is the actual owned tick entrypoint, not a synthetic visible
    // frame. Detached view dispatch is expected to remain quiet.
    [link _handleDisplayLink:firstDriver];
    assert(callbacks == 0 && link.currentUpdateInfo == nil && view.window == nil);
    link.preferredFrameRateRange = second;
    assert(ownedDriver(link) == firstDriver);
    assert(CAFrameRateRangeIsEqualToRange(firstDriver.preferredFrameRateRange, nativeSecond));
    link.enabled = NO;
    assert(!link.isEnabled && ownedDriver(link) == nil);
    assert(CAFrameRateRangeIsEqualToRange(link.preferredFrameRateRange, second));
    link.enabled = YES;
    CADisplayLink *secondDriver = ownedDriver(link);
    assert(link.isEnabled && secondDriver != nil && secondDriver != firstDriver);
    assert(CAFrameRateRangeIsEqualToRange(secondDriver.preferredFrameRateRange, nativeSecond));
    [link _handleDisplayLink:secondDriver];
    assert(callbacks == 0 && link.currentUpdateInfo == nil);
    link.enabled = NO;

    UIUpdateLink *disabledFirst = [UIUpdateLink updateLinkForView:view];
    disabledFirst.enabled = NO;
    [disabledFirst addActionWithHandler:^(id owner, id info) {
        (void)owner; (void)info;
        callbacks++;
    }];
    assert(ownedDriver(disabledFirst) == nil && ownedActionCount(disabledFirst) == 1);
    disabledFirst.enabled = YES;
    assert(ownedDriver(disabledFirst) != nil);
    [disabledFirst _handleDisplayLink:ownedDriver(disabledFirst)];
    assert(callbacks == 0 && disabledFirst.currentUpdateInfo == nil);
    disabledFirst.enabled = NO;
    checkpoint("UIKIT_UPDATE_DETACHED_DRIVER_PASS ranges=forwarded disabledRegistration=noDriver reenabled=driver detachedCallbacks=none");

    // The native driver retains a weak proxy, not the link itself. This
    // remains observable without a visible window or actual vsync callback.
    __weak UIUpdateLink *releasedOwner;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) UIUpdateLink *temporary =
            [UIUpdateLink updateLinkForView:view actionHandler:^(id owner, id info) {
                (void)owner; (void)info;
            }];
        releasedOwner = temporary;
        assert(temporary.isEnabled && ownedDriver(temporary) != nil);
    }
    assert(releasedOwner == nil);

    __weak UIView *releasedView;
    UIUpdateLink *releasedLink;
    CADisplayLink *releasedDriver;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) UIView *temporary = detachedView();
        releasedView = temporary;
        releasedLink = [UIUpdateLink updateLinkForView:temporary actionHandler:^(id owner, id info) {
            (void)owner; (void)info;
            callbacks++;
        }];
        releasedDriver = ownedDriver(releasedLink);
        assert(releasedDriver != nil);
    }
    assert(releasedView == nil && releasedLink.isEnabled);
    [releasedLink _handleDisplayLink:releasedDriver];
    assert(ownedDriver(releasedLink) == nil && releasedLink.isEnabled && callbacks == 0);
    releasedLink.enabled = NO;
    releasedLink.enabled = YES;
    assert(ownedDriver(releasedLink) == nil && releasedLink.isEnabled);
    releasedLink.enabled = NO;
    checkpoint("UIKIT_UPDATE_DETACHED_LIFECYCLE_PASS default=enabled ranges=forwarded disabled=quiet reenabled=driver owner=released view=released");
}

static void verifyExpiredTargets(void) {
    UIView *view = detachedView();
    UIUpdateLink *targetOnly = [UIUpdateLink updateLinkForView:view];
    __weak DetachedActionTarget *expiredTarget;
    CADisplayLink *expiredDriver;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) DetachedActionTarget *target = [[DetachedActionTarget alloc] init];
        expiredTarget = target;
        [targetOnly addActionWithTarget:target selector:@selector(onUpdate:info:)];
        expiredDriver = ownedDriver(targetOnly);
        assert(expiredDriver != nil && ownedActionCount(targetOnly) == 1);
        [targetOnly _handleDisplayLink:expiredDriver];
        assert(target.calls == 0 && targetOnly.currentUpdateInfo == nil);
    }
    assert(expiredTarget == nil && targetOnly.isEnabled && ownedDriver(targetOnly) == expiredDriver);
    // The expired-target cleanup runs before the detached visibility gate.
    [targetOnly _handleDisplayLink:expiredDriver];
    assert(targetOnly.isEnabled && ownedDriver(targetOnly) == nil && ownedActionCount(targetOnly) == 0);
    checkpoint("UIKIT_UPDATE_DETACHED_EXPIRED_DRIVER_PASS target=released driver=stopped enabled=preserved");
    targetOnly.enabled = NO;
    targetOnly.enabled = YES;
    assert(ownedDriver(targetOnly) == nil && targetOnly.isEnabled);
    __block NSUInteger liveCalls = 0;
    [targetOnly addActionWithHandler:^(id owner, id info) {
        (void)owner; (void)info;
        liveCalls++;
    }];
    CADisplayLink *restarted = ownedDriver(targetOnly);
    assert(restarted != nil && restarted != expiredDriver && ownedActionCount(targetOnly) == 1);
    [targetOnly _handleDisplayLink:restarted];
    assert(liveCalls == 0 && targetOnly.currentUpdateInfo == nil);
    targetOnly.enabled = NO;

    // A weak target can expire while disabled, without any real tick. The
    // normal enable path must prune it before allocating a new driver.
    UIUpdateLink *disabled = [UIUpdateLink updateLinkForView:view];
    __weak DetachedActionTarget *expiredWhileDisabled;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) DetachedActionTarget *target = [[DetachedActionTarget alloc] init];
        expiredWhileDisabled = target;
        [disabled addActionWithTarget:target selector:@selector(onUpdate:info:)];
        assert(ownedDriver(disabled) != nil);
        disabled.enabled = NO;
        assert(ownedDriver(disabled) == nil);
    }
    assert(expiredWhileDisabled == nil && ownedActionCount(disabled) == 1);
    disabled.enabled = YES;
    assert(disabled.isEnabled && ownedDriver(disabled) == nil && ownedActionCount(disabled) == 0);
    disabled.enabled = NO;

    // The same early pruning must not remove a live handler. This does not
    // claim dispatch or mid-callback expiry in a visible scene.
    UIUpdateLink *mixed = [UIUpdateLink updateLinkForView:view];
    [mixed addActionWithHandler:^(id owner, id info) {
        (void)owner; (void)info;
        liveCalls++;
    }];
    CADisplayLink *mixedDriver = ownedDriver(mixed);
    __weak DetachedActionTarget *mixedTarget;
    @autoreleasepool {
        __attribute__((objc_precise_lifetime)) DetachedActionTarget *target = [[DetachedActionTarget alloc] init];
        mixedTarget = target;
        [mixed addActionWithTarget:target selector:@selector(onUpdate:info:)];
        assert(ownedDriver(mixed) == mixedDriver && ownedActionCount(mixed) == 2);
    }
    assert(mixedTarget == nil);
    [mixed _handleDisplayLink:mixedDriver];
    assert(ownedDriver(mixed) == mixedDriver && ownedActionCount(mixed) == 1);
    assert(liveCalls == 0 && mixed.currentUpdateInfo == nil);
    mixed.enabled = NO;
    checkpoint("UIKIT_UPDATE_DETACHED_EXPIRED_TARGET_PASS detached=stopped disabled=quiet restart=driverOnly mixed=preserved callbacks=none");
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2 || (strcmp(argv[1], "lifecycle") != 0 && strcmp(argv[1], "expired-targets") != 0)) {
            fputs("usage: UpdateLinkDetachedClient lifecycle|expired-targets\n", stderr);
            return 2;
        }
        printf("UIKIT_UPDATE_DETACHED_ENTRY mode=%s\n", argv[1]);
        fflush(stdout);
        assert([NSThread isMainThread]);
        if (strcmp(argv[1], "lifecycle") == 0) {
            verifyLifecycle();
        } else {
            verifyExpiredTargets();
        }
        return 0;
    }
}
