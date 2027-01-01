#import <UIKit/UIKit.h>

@interface UIUpdateActionPhase : NSObject
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterUpdateScheduled;
@property (class, nonatomic, readonly) UIUpdateActionPhase *beforeEventDispatch;
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterEventDispatch;
@property (class, nonatomic, readonly) UIUpdateActionPhase *beforeCADisplayLinkDispatch;
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterCADisplayLinkDispatch;
@property (class, nonatomic, readonly) UIUpdateActionPhase *beforeCATransactionCommit;
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterCATransactionCommit;
@property (class, nonatomic, readonly) UIUpdateActionPhase *beforeLowLatencyEventDispatch;
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterLowLatencyEventDispatch;
@property (class, nonatomic, readonly) UIUpdateActionPhase *beforeLowLatencyCATransactionCommit;
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterLowLatencyCATransactionCommit;
@property (class, nonatomic, readonly) UIUpdateActionPhase *afterUpdateComplete;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)_initWithName:(NSString *)name NS_DESIGNATED_INITIALIZER;
@end

@implementation UIUpdateActionPhase {
    NSString *_name;
}

- (instancetype)_initWithName:(NSString *)name {
    self = [super init];
    if (self) {
        _name = [name copy];
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<UIUpdateActionPhase: %@>", _name];
}

#define OMNIKIT_PHASE(selectorName) \
+ (UIUpdateActionPhase *)selectorName { \
    static UIUpdateActionPhase *phase; \
    static dispatch_once_t onceToken; \
    dispatch_once(&onceToken, ^{ \
        phase = [[UIUpdateActionPhase alloc] _initWithName:@#selectorName]; \
    }); \
    return phase; \
}

OMNIKIT_PHASE(afterUpdateScheduled)
OMNIKIT_PHASE(beforeEventDispatch)
OMNIKIT_PHASE(afterEventDispatch)
OMNIKIT_PHASE(beforeCADisplayLinkDispatch)
OMNIKIT_PHASE(afterCADisplayLinkDispatch)
OMNIKIT_PHASE(beforeCATransactionCommit)
OMNIKIT_PHASE(afterCATransactionCommit)
OMNIKIT_PHASE(beforeLowLatencyEventDispatch)
OMNIKIT_PHASE(afterLowLatencyEventDispatch)
OMNIKIT_PHASE(beforeLowLatencyCATransactionCommit)
OMNIKIT_PHASE(afterLowLatencyCATransactionCommit)
OMNIKIT_PHASE(afterUpdateComplete)

#undef OMNIKIT_PHASE

@end
