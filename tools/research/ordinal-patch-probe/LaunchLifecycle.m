#import <UIKit/UIKit.h>
#include <stdio.h>
#include <unistd.h>

#if OMNIKIT_REQUEST_TEST_SCENE
static void requestTestScene(void) {
    UIApplication *app = UIApplication.sharedApplication;
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.anthropic.claude"] ||
        app.connectedScenes.count || app.applicationState != UIApplicationStateBackground) {
        return;
    }
    fprintf(stderr, "LIFECYCLE requesting scene uid=%u\n", (unsigned)getuid());
    [app requestSceneSessionActivation:nil userActivity:nil options:nil errorHandler:^(NSError *error) {
        fprintf(stderr, "LIFECYCLE rejected domain=%s code=%ld\n",
                error.domain.UTF8String, (long)error.code);
    }];
}
#endif

static void reportWindows(void) {
    UIApplication *app = UIApplication.sharedApplication;
    NSUInteger active = 0, visible = 0;
    for (UIScene *scene in app.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive ||
            ![scene isKindOfClass:UIWindowScene.class]) continue;
        active++;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow && !window.hidden && window.alpha > 0 &&
                !CGRectIsEmpty(window.bounds) && window.rootViewController.viewIfLoaded.window == window) {
                visible++;
            }
        }
    }
    fprintf(stderr, "LIFECYCLE state=%ld scenes=%lu active=%lu visibleKeyWindows=%lu\n",
            (long)app.applicationState, (unsigned long)app.connectedScenes.count,
            (unsigned long)active, (unsigned long)visible);
}

// Only for the research launch. Never log scene contents or notification payloads.
__attribute__((constructor))
static void observeLaunch(void) {
    @autoreleasepool {
        NSArray<NSString *> *names = @[
            UIApplicationDidFinishLaunchingNotification,
            UIApplicationDidBecomeActiveNotification,
            UISceneWillConnectNotification,
            UISceneDidActivateNotification,
            UIApplicationDidEnterBackgroundNotification,
        ];
        for (NSString *name in names) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
                usingBlock:^(NSNotification *note) {
                    fprintf(stderr, "LIFECYCLE %s\n", note.name.UTF8String);
#if OMNIKIT_REQUEST_TEST_SCENE
                    if ([note.name isEqualToString:UIApplicationDidFinishLaunchingNotification]) {
                        dispatch_async(dispatch_get_main_queue(), ^{ requestTestScene(); });
                    }
#endif
                    if ([note.name isEqualToString:UISceneDidActivateNotification]) {
                        dispatch_async(dispatch_get_main_queue(), ^{ reportWindows(); });
                    }
                }];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            reportWindows();
        });
    }
}
