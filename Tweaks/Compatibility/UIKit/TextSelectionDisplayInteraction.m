#import <UIKit/UIKit.h>
#include <math.h>

@protocol UITextSelectionDisplayInteractionDelegate;
@class UITextSelectionDisplayInteraction;

// The iOS 17 SDK is not needed to call this documented optional public
// delegate selector. Keep the typed call local; do not declare or export the
// newer system protocol or selection-view ABI.
@protocol OmniKitSelectionContainerProviding <NSObject>
@optional
- (nullable UIView *)selectionContainerViewBelowTextForSelectionDisplayInteraction:(UITextSelectionDisplayInteraction *)interaction;
@end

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

// Only position views supplied by the owning client. UIKit 16 does not provide
// the newer selection-view protocols or native widgets/gesture coordination.
static BOOL OmniSelectionRectUsable(CGRect rect) {
    return !CGRectIsNull(rect) && !CGRectIsInfinite(rect) && !CGRectIsEmpty(rect) &&
        isfinite(rect.origin.x) && isfinite(rect.origin.y) &&
        isfinite(rect.size.width) && isfinite(rect.size.height);
}

static UIView *OmniSelectionRoot(UIView *view) {
    while (view.superview) {
        view = view.superview;
    }
    return view;
}

static UIView *OmniSelectionCoordinateView(id<UITextInput> input) {
    if ([input respondsToSelector:@selector(textInputView)] && input.textInputView) {
        return input.textInputView;
    }
    // UITextInput documents a responder-chain view as the fallback coordinate
    // space when its optional textInputView property is not implemented.
    if ([input isKindOfClass:UIResponder.class]) {
        for (UIResponder *responder = (UIResponder *)input; responder; responder = responder.nextResponder) {
            if ([responder isKindOfClass:UIView.class]) {
                return (UIView *)responder;
            }
        }
    }
    return nil;
}

static CGRect OmniSelectionConvert(CGRect rect, UIView *source, UIView *host) {
    if (!source || !OmniSelectionRectUsable(rect) ||
        OmniSelectionRoot(source) != OmniSelectionRoot(host)) {
        return CGRectNull;
    }
    CGRect converted = [host convertRect:rect fromView:source];
    return OmniSelectionRectUsable(converted) ? converted : CGRectNull;
}

static void OmniSelectionHide(UIView *view, UIView *host) {
    if (view && view != host && ![host isDescendantOfView:view] &&
        (!view.superview || view.superview == host)) {
        view.hidden = YES;
    }
}

static void OmniSelectionDetach(UIView *view, UIView *host) {
    if (host && view.superview == host) {
        [view removeFromSuperview];
    }
}

static void OmniSelectionDetachViews(UIView *cursor, UIView *highlight, NSArray<UIView *> *handles, UIView *container) {
    OmniSelectionDetach(cursor, container);
    OmniSelectionDetach(highlight, container);
    for (UIView *handle in handles) {
        OmniSelectionDetach(handle, container);
    }
}

static BOOL OmniSelectionContainerInsideManagedView(UIView *container, UIView *view) {
    return view && (container == view || [container isDescendantOfView:view]);
}

static BOOL OmniSelectionAttach(UIView *view, UIView *host) {
    if (!view || view == host || [host isDescendantOfView:view]) {
        return NO;
    }
    if (view.superview == host) {
        return YES;
    }
    // Do not steal a view which the owner has independently reparented.
    if (view.superview) {
        return NO;
    }
    view.hidden = YES;
    [host addSubview:view];
    return YES;
}

@implementation UITextSelectionDisplayInteraction {
    __weak UIView *_view;
    __weak id<UITextInput> _textInput;
    __weak id<UITextSelectionDisplayInteractionDelegate> _delegate;
    __weak UIView *_managedContainer;
    BOOL _resolvingContainer;
    NSUInteger _attachmentGeneration;
    BOOL _needsSelectionUpdate;
    NSUInteger _updateGeneration;
}

@synthesize view = _view;
@synthesize textInput = _textInput;
@synthesize delegate = _delegate;
@synthesize activated = _activated;
@synthesize cursorView = _cursorView;
@synthesize highlightView = _highlightView;
@synthesize handleViews = _handleViews;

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

- (UIView *)currentManagedContainer {
    return _managedContainer ?: _view;
}

- (void)hideManagedViews {
    UIView *container = [self currentManagedContainer];
    OmniSelectionHide(_cursorView, container);
    OmniSelectionHide(_highlightView, container);
    for (UIView *handle in _handleViews) {
        OmniSelectionHide(handle, container);
    }
}

- (void)dealloc {
    // UIInteraction lifecycle is main-thread UI work. A delegated sibling
    // container may outlive the interaction's host, so clean up only views
    // that still belong to our recorded container.
    if ([NSThread isMainThread]) {
        OmniSelectionDetachViews(_cursorView, _highlightView, _handleViews, _managedContainer);
    }
}

- (void)cancelPendingUpdate {
    _needsSelectionUpdate = NO;
    _updateGeneration++;
}

- (void)willMoveToView:(nullable UIView *)view {
    if (![NSThread isMainThread]) {
        return;
    }
    if (_view && _view != view) {
        [self cancelPendingUpdate];
        [self hideManagedViews];
        OmniSelectionDetachViews(_cursorView, _highlightView, _handleViews, [self currentManagedContainer]);
        _managedContainer = nil;
    }
}

- (void)didMoveToView:(nullable UIView *)view {
    if (![NSThread isMainThread]) {
        return;
    }
    _attachmentGeneration++;
    _view = view;
    if (view) {
        [self setNeedsSelectionUpdate];
    }
}

- (void)setActivated:(BOOL)activated {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ weakSelf.activated = activated; });
        return;
    }
    _activated = activated;
    if (activated) {
        [self setNeedsSelectionUpdate];
    } else {
        [self cancelPendingUpdate];
        [self hideManagedViews];
    }
}

- (void)setCursorView:(UIView *)view {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ weakSelf.cursorView = view; });
        return;
    }
    if (_cursorView != view) {
        OmniSelectionDetach(_cursorView, [self currentManagedContainer]);
        _cursorView = view;
        OmniSelectionHide(view, [self currentManagedContainer]);
        [self setNeedsSelectionUpdate];
    }
}

- (void)setHighlightView:(UIView *)view {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ weakSelf.highlightView = view; });
        return;
    }
    if (_highlightView != view) {
        OmniSelectionDetach(_highlightView, [self currentManagedContainer]);
        _highlightView = view;
        OmniSelectionHide(view, [self currentManagedContainer]);
        [self setNeedsSelectionUpdate];
    }
}

- (void)setHandleViews:(NSArray<UIView *> *)views {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        NSArray<UIView *> *snapshot = [views copy];
        dispatch_async(dispatch_get_main_queue(), ^{ weakSelf.handleViews = snapshot; });
        return;
    }
    for (UIView *handle in _handleViews) {
        if (!views || [views indexOfObjectIdenticalTo:handle] == NSNotFound) {
            OmniSelectionDetach(handle, [self currentManagedContainer]);
        }
    }
    _handleViews = [views copy] ?: @[];
    for (UIView *handle in _handleViews) {
        OmniSelectionHide(handle, [self currentManagedContainer]);
    }
    [self setNeedsSelectionUpdate];
}

- (void)setNeedsSelectionUpdate {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf setNeedsSelectionUpdate]; });
        return;
    }
    if (!_view || !_activated || _needsSelectionUpdate) {
        return;
    }
    _needsSelectionUpdate = YES;
    NSUInteger generation = ++_updateGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        UITextSelectionDisplayInteraction *interaction = weakSelf;
        if (interaction && interaction->_needsSelectionUpdate && interaction->_updateGeneration == generation) {
            [interaction layoutManagedSubviews];
        }
    });
}

- (nullable UIView *)resolveManagedContainerForHost:(UIView *)host input:(id<UITextInput>)input {
    // Prevent recursive layout while the delegate chooses the parent or
    // when a caller-supplied view is detached from our former container.
    NSUInteger attachment = _attachmentGeneration;
    _resolvingContainer = YES;
    @try {
        UIView *container = host;
        id<OmniKitSelectionContainerProviding> delegate = (id)_delegate;
        if ([delegate respondsToSelector:@selector(selectionContainerViewBelowTextForSelectionDisplayInteraction:)]) {
            UIView *provided = [delegate selectionContainerViewBelowTextForSelectionDisplayInteraction:self];
            // Do not attach stale views if the callback removed, moved, or
            // deactivated the interaction.
            if (_attachmentGeneration != attachment || _view != host || _textInput != input || !_activated) {
                return nil;
            }
            if (provided) {
                container = provided;
            }
        }
        // Do not attach outside the owned hierarchy or create a subview cycle.
        if (OmniSelectionRoot(container) != OmniSelectionRoot(host) ||
            OmniSelectionContainerInsideManagedView(container, _cursorView) ||
            OmniSelectionContainerInsideManagedView(container, _highlightView)) {
            return nil;
        }
        for (UIView *handle in _handleViews) {
            if (OmniSelectionContainerInsideManagedView(container, handle)) {
                return nil;
            }
        }
        UIView *oldContainer = _managedContainer;
        if (oldContainer && oldContainer != container) {
            // Move only views still parented by our previous container. A view
            // independently reparented by its owner is not ours to steal.
            OmniSelectionDetachViews(_cursorView, _highlightView, _handleViews, oldContainer);
        }
        if (_attachmentGeneration != attachment || _view != host || _textInput != input || !_activated) {
            return nil;
        }
        _managedContainer = container;
        return container;
    } @finally {
        _resolvingContainer = NO;
    }
}

- (void)layoutManagedSubviews {
    if (![NSThread isMainThread]) {
        [self setNeedsSelectionUpdate];
        return;
    }
    // A delegate may request layout from inside its container callback.
    // The outer layout samples fresh selection state after it returns.
    if (_resolvingContainer) {
        // If a nested run loop consumed a queued request, the outer layout
        // will sample its state. Do not leave a pending flag without work.
        if (_needsSelectionUpdate) {
            [self cancelPendingUpdate];
        }
        return;
    }
    [self cancelPendingUpdate];
    [self hideManagedViews];
    UIView *host = _view;
    id<UITextInput> input = _textInput;
    if (!host || !_activated || !input) {
        return;
    }
    UIView *container = [self resolveManagedContainerForHost:host input:input];
    if (!container) {
        return;
    }

    UITextRange *range = input.selectedTextRange;
    if (!range) {
        return;
    }
    UIView *source = OmniSelectionCoordinateView(input);
    if (!source || OmniSelectionRoot(source) != OmniSelectionRoot(container)) {
        return;
    }

    if (range.isEmpty) {
        CGRect caret = OmniSelectionConvert([input caretRectForPosition:range.start], source, container);
        if (!CGRectIsNull(caret) && OmniSelectionAttach(_cursorView, container)) {
            _cursorView.frame = caret;
            _cursorView.hidden = NO;
        }
        return;
    }

    // One supplied UIView cannot represent disjoint/multiline highlights. Only
    // show its frame if the valid rectangles actually occupy one continuous
    // band; otherwise keep the highlight hidden rather than drawing a false
    // bounding box. Ignore zero-area selection boundary rectangles.
    NSMutableArray<NSValue *> *bandRects = [NSMutableArray array];
    for (UITextSelectionRect *selection in [input selectionRectsForRange:range]) {
        CGRect rect = OmniSelectionConvert(selection.rect, source, container);
        if (!CGRectIsNull(rect)) {
            [bandRects addObject:[NSValue valueWithCGRect:rect]];
        }
    }
    // UITextInput does not specify spatial order for its selection rects.
    // Merge left-to-right so a bridge arriving later cannot be mistaken for
    // a permanent gap. Validation and the same-band tolerance stay unchanged.
    [bandRects sortUsingComparator:^NSComparisonResult(NSValue *left, NSValue *right) {
        CGFloat leftX = CGRectGetMinX(left.CGRectValue);
        CGFloat rightX = CGRectGetMinX(right.CGRectValue);
        if (leftX < rightX) { return NSOrderedAscending; }
        if (leftX > rightX) { return NSOrderedDescending; }
        return NSOrderedSame;
    }];
    CGRect highlight = CGRectNull;
    BOOL continuousBand = YES;
    for (NSValue *value in bandRects) {
        CGRect rect = value.CGRectValue;
        if (!CGRectIsNull(highlight) &&
            (fabs(CGRectGetMinY(rect) - CGRectGetMinY(highlight)) > 0.5 ||
             fabs(CGRectGetMaxY(rect) - CGRectGetMaxY(highlight)) > 0.5 ||
             CGRectGetMinX(rect) > CGRectGetMaxX(highlight) + 0.5 ||
             CGRectGetMaxX(rect) < CGRectGetMinX(highlight) - 0.5)) {
            continuousBand = NO;
        }
        highlight = CGRectUnion(highlight, rect);
    }
    if (continuousBand && OmniSelectionRectUsable(highlight) && OmniSelectionAttach(_highlightView, container)) {
        _highlightView.frame = highlight;
        _highlightView.hidden = NO;
    }

    // Approximate endpoint placement only; preserve the caller's handle size.
    // No claim about native handle appearance, vertical writing, or gestures.
    NSArray<UITextPosition *> *endpoints = @[range.start, range.end];
    for (NSUInteger i = 0; i < MIN(_handleViews.count, endpoints.count); i++) {
        UIView *handle = _handleViews[i];
        CGRect caret = OmniSelectionConvert([input caretRectForPosition:endpoints[i]], source, container);
        if (!CGRectIsNull(caret) && OmniSelectionRectUsable(handle.bounds) && OmniSelectionAttach(handle, container)) {
            handle.center = CGPointMake(CGRectGetMidX(caret), CGRectGetMaxY(caret));
            handle.hidden = NO;
        }
    }
}

@end
