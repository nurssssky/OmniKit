#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static id ok_ret_nil(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return nil;
}

static NSInteger ok_ret_zero(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return 0;
}

static void ok_noop_inv(id self, SEL _cmd, NSInvocation *inv) {
    (void)self;
    (void)_cmd;
    (void)inv;
}

static NSMethodSignature *ok_method_sig(id self, SEL _cmd, SEL sel) {
    (void)self;
    (void)_cmd;
    (void)sel;
    return [NSMethodSignature signatureWithObjCTypes:"@@:"];
}

static BOOL ok_responds(id self, SEL _cmd, SEL sel) {
    (void)self;
    (void)_cmd;
    (void)sel;
    return NO;
}

__attribute__((constructor))
static void ok_avaudio_compat_init(void) {
    Class cls = objc_getClass("AVAudioApplication");
    if (!cls) return;
    Class meta = object_getClass(cls);
    if (meta) {
        class_addMethod(meta, NSSelectorFromString(@"sharedInstance"), (IMP)ok_ret_nil, "@@:");
        class_addMethod(meta, NSSelectorFromString(@"requestRecordPermissionWithCompletionHandler:"), (IMP)ok_ret_zero, "v@:@?");
        class_addMethod(meta, @selector(methodSignatureForSelector:), (IMP)ok_method_sig, "@@::");
        class_addMethod(meta, @selector(forwardInvocation:), (IMP)ok_noop_inv, "v@:@");
        class_addMethod(meta, @selector(respondsToSelector:), (IMP)ok_responds, "B@::");
    }
    class_addMethod(cls, NSSelectorFromString(@"recordPermission"), (IMP)ok_ret_zero, "q@:");
    class_addMethod(cls, @selector(methodSignatureForSelector:), (IMP)ok_method_sig, "@@::");
    class_addMethod(cls, @selector(forwardInvocation:), (IMP)ok_noop_inv, "v@:@");
    class_addMethod(cls, @selector(respondsToSelector:), (IMP)ok_responds, "B@::");
}
