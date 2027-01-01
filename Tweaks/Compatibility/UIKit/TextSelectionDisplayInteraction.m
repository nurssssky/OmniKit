#import <UIKit/UIKit.h>

@protocol UITextSelectionDisplayInteractionDelegate;

@interface UITextSelectionDisplayInteraction : NSObject <UIInteraction>
@property (nonatomic, readwrite, assign, getter=isActivated) BOOL activated;
@property (nonatomic, weak, readonly, nullable) id<UITextInput> textInput;
@property (nonatomic, weak, readonly, nullable) id<UITextSelectionDisplayInteractionDelegate> delegate;
@property (nonatomic, weak, readonly, nullable) UIView *view;
@property (nonatomic, strong, nullable) UIView *cursorView;
@property (nonatomic, strong, nullable) UIView *highlightView;
@property (nonatomic, copy) NSArray<UIView *> *handleViews;

- (instancetype)initWithTextInput:(id<UITextInput>)textInput
                         delegate:(nullable id<UITextSelectionDisplayInteractionDelegate>)delegate NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (void)layoutManagedSubviews;
- (void)setNeedsSelectionUpdate;
@end

@implementation UITextSelectionDisplayInteraction {
    __weak UIView *_view;
    __weak id<UITextInput> _textInput;
    __weak id<UITextSelectionDisplayInteractionDelegate> _delegate;
    BOOL _needsSelectionUpdate;
}

@synthesize view = _view;
@synthesize textInput = _textInput;
@synthesize delegate = _delegate;

- (instancetype)initWithTextInput:(id<UITextInput>)textInput
                         delegate:(nullable id<UITextSelectionDisplayInteractionDelegate>)delegate {
    self = [super init];
    if (self) {
        _textInput = textInput;
        _delegate = delegate;
        _activated = YES;
        _handleViews = @[];
    }
    return self;
}

- (void)willMoveToView:(nullable UIView *)view {
    if (_view && _view != view) {
        [_cursorView removeFromSuperview];
        [_highlightView removeFromSuperview];
        for (UIView *handle in _handleViews) {
            [handle removeFromSuperview];
        }
    }
}

- (void)didMoveToView:(nullable UIView *)view {
    _view = view;
    if (view) {
        [self setNeedsSelectionUpdate];
    }
}

- (void)setActivated:(BOOL)activated {
    _activated = activated;
    BOOL hidden = !activated;
    _cursorView.hidden = hidden;
    _highlightView.hidden = hidden;
    for (UIView *handle in _handleViews) {
        handle.hidden = hidden;
    }
}

- (void)setNeedsSelectionUpdate {
    _needsSelectionUpdate = YES;
}

- (void)layoutManagedSubviews {
    _needsSelectionUpdate = NO;
    UIView *host = _view;
    if (!host) {
        return;
    }
    if (_highlightView && _highlightView.superview != host) {
        [host addSubview:_highlightView];
    }
    if (_cursorView && _cursorView.superview != host) {
        [host addSubview:_cursorView];
    }
    for (UIView *handle in _handleViews) {
        if (handle.superview != host) {
            [host addSubview:handle];
        }
    }
    id<UITextInput> input = _textInput;
    UITextRange *range = input ? input.selectedTextRange : nil;
    BOOL hasRange = range && !range.isEmpty;
    _cursorView.hidden = !_activated || hasRange;
    _highlightView.hidden = !_activated || !hasRange;
    for (UIView *handle in _handleViews) {
        handle.hidden = !_activated || !hasRange;
    }
}

@end
