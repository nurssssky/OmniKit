// Owned direct-source fixture. Use its actual local class declaration; do not
// also link the packaged UIUpdateLink implementation. This client drives the
// adapter's shared dispatch method, without depending on display-refresh timing.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "../../Tweaks/Compatibility/UIKit/UpdateLink.m"
#pragma clang diagnostic pop
#include <assert.h>
#include <stdio.h>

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

int main(void) {
    @autoreleasepool {
        FixtureTickTarget *tickTarget = [[FixtureTickTarget alloc] init];
        CADisplayLink *sample = [CADisplayLink displayLinkWithTarget:tickTarget selector:@selector(tick:)];
        assert(sample != nil);
        UIUpdateInfo *info = [[UIUpdateInfo alloc] initWithDisplayLink:sample];
        [sample invalidate];
        assert(info.modelTime > 0);

        FixtureVisibilityWindow *window = [[FixtureVisibilityWindow alloc] initWithFrame:CGRectMake(0, 0, 200, 200)];
        UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
        UIUpdateLink *link = [UIUpdateLink updateLinkForView:view];
        __block NSUInteger callbacks = 0;
        [link addActionWithHandler:^(id owner, id updateInfo) {
            assert([(UIUpdateLink *)owner currentUpdateInfo] == updateInfo);
            callbacks++;
        }];
        link.enabled = YES;
        [link _dispatchUpdateInfo:info];
        assert(link.isEnabled && callbacks == 0 && link.currentUpdateInfo == nil);

        [window addSubview:view];
        assert(view.window == window && window.isHidden);
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 0 && link.isEnabled);
        window.fixtureVisible = YES;
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 1 && link.currentUpdateInfo == nil);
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
        assert(callbacks == 2 && !link.isEnabled && link.currentUpdateInfo == nil);
        link.enabled = YES;
        [link _dispatchUpdateInfo:info];
        assert(callbacks == 3 && link.isEnabled);
        link.enabled = NO;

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
            releasedLink.enabled = YES;
            assert(releasedView == temporary && releasedLink.isEnabled);
        }
        assert(releasedView == nil && releasedLink.isEnabled);
        [releasedLink _dispatchUpdateInfo:info];
        releasedLink.enabled = NO;
        releasedLink.enabled = YES;
        [releasedLink _dispatchUpdateInfo:info];
        assert(releasedCallbacks == 0 && releasedLink.isEnabled);
        releasedLink.enabled = NO;

        // Distinguish the non-view factory from an expired view association.
        // Scene scheduling itself is deliberately unchanged by this patch.
        UIUpdateLink *nonView = [UIUpdateLink updateLinkForWindowScene:nil];
        __block NSUInteger genericCallbacks = 0;
        [nonView addActionWithHandler:^(id owner, id updateInfo) {
            (void)owner; (void)updateInfo;
            genericCallbacks++;
        }];
        nonView.enabled = YES;
        [nonView _dispatchUpdateInfo:info];
        assert(genericCallbacks == 1);
        nonView.enabled = NO;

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
        puts("UIKIT_UPDATE_LINK_VISIBILITY_PASS detached=quiet hidden=quiet visible=called reattached=called released=quiet generic=called reentrant=stopped");
    }
    return 0;
}
