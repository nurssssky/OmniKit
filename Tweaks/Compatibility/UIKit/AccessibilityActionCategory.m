#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// Earlier systems can store and retrieve the category. Their accessibility
// menu still puts the action in the default group.
NSString *UIAccessibilityCustomActionCategoryEdit;
static char categoryKey;

static NSString *actionCategory(UIAccessibilityCustomAction *action, SEL selector) {
    return objc_getAssociatedObject(action, &categoryKey);
}

static void setActionCategory(UIAccessibilityCustomAction *action, SEL selector, NSString *category) {
    objc_setAssociatedObject(action, &categoryKey, category, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

__attribute__((constructor))
static void initializeActionCategory(void) {
    @autoreleasepool {
        Class cls = [UIAccessibilityCustomAction class];
        NSBundle *bundle = [NSBundle bundleForClass:cls];
        UIAccessibilityCustomActionCategoryEdit = [bundle localizedStringForKey:@"Edit" value:@"Edit" table:nil];
        SEL getter = NSSelectorFromString(@"category");
        SEL setter = NSSelectorFromString(@"setCategory:");
        if (!class_getInstanceMethod(cls, getter) && !class_getInstanceMethod(cls, setter)) {
            class_addMethod(cls, getter, (IMP)actionCategory, "@@:");
            class_addMethod(cls, setter, (IMP)setActionCategory, "v@:@");
        }
    }
}
