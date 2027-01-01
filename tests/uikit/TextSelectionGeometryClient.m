// Owned direct-source fixture for the iOS 16 adapter. Include its own source
// declaration rather than inventing a declaration in the old Apple SDK. This
// standalone client must NOT also link the packaged UIKit class implementation.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "../../Tweaks/Compatibility/UIKit/TextSelectionDisplayInteraction.m"
#pragma clang diagnostic pop
#include <assert.h>
#include <stdio.h>

@interface FixturePosition : UITextPosition
@property (nonatomic) CGFloat x;
@end
@implementation FixturePosition
@end

@interface FixtureRange : UITextRange
@property (nonatomic, strong) FixturePosition *first;
@property (nonatomic, strong) FixturePosition *last;
+ (instancetype)from:(CGFloat)first to:(CGFloat)last;
@end
@implementation FixtureRange
+ (instancetype)from:(CGFloat)first to:(CGFloat)last {
    FixtureRange *range = [[self alloc] init];
    range.first = [[FixturePosition alloc] init];
    range.last = [[FixturePosition alloc] init];
    range.first.x = first;
    range.last.x = last;
    return range;
}
- (UITextPosition *)start { return self.first; }
- (UITextPosition *)end { return self.last; }
- (BOOL)isEmpty { return self.first.x == self.last.x; }
@end

@interface FixtureSelectionRect : UITextSelectionRect
@property (nonatomic) CGRect geometry;
+ (instancetype)withRect:(CGRect)rect;
@end
@implementation FixtureSelectionRect
+ (instancetype)withRect:(CGRect)rect {
    FixtureSelectionRect *selection = [[self alloc] init];
    selection.geometry = rect;
    return selection;
}
- (CGRect)rect { return self.geometry; }
- (NSWritingDirection)writingDirection { return NSWritingDirectionLeftToRight; }
- (BOOL)containsStart { return YES; }
- (BOOL)containsEnd { return YES; }
- (BOOL)isVertical { return NO; }
@end

// A real public UIKit text field supplies deterministic public UITextInput
// geometry. Let UIKit use its own positions/ranges during ordinary field work;
// only the owned interaction's synthetic geometry is under test.
@interface FixtureTextField : UITextField
@property (nonatomic, strong, nullable) UITextRange *fixtureRange;
@property (nonatomic) BOOL fixtureSelectionEnabled;
@property (nonatomic) BOOL disjointSelection;
@property (nonatomic) BOOL unorderedBand;
@property (nonatomic) BOOL sameBandGap;
@property (nonatomic) BOOL invalidCaret;
@end
@implementation FixtureTextField
- (UITextRange *)selectedTextRange {
    return self.fixtureSelectionEnabled ? self.fixtureRange : super.selectedTextRange;
}
- (void)setSelectedTextRange:(UITextRange *)range {
    if (self.fixtureSelectionEnabled && (!range || [range isKindOfClass:FixtureRange.class])) {
        self.fixtureRange = range;
    } else {
        [super setSelectedTextRange:range];
    }
}
- (UIView *)textInputView { return self; }
- (CGRect)caretRectForPosition:(UITextPosition *)position {
    if (![position isKindOfClass:FixturePosition.class]) {
        return [super caretRectForPosition:position];
    }
    if (self.invalidCaret) {
        return CGRectNull;
    }
    CGFloat x = [(FixturePosition *)position x];
    return CGRectMake(x, 8, 2, 15);
}
- (NSArray<UITextSelectionRect *> *)selectionRectsForRange:(UITextRange *)range {
    if (![range isKindOfClass:FixtureRange.class]) {
        return [super selectionRectsForRange:range];
    }
    CGFloat first = [(FixturePosition *)range.start x];
    CGFloat last = [(FixturePosition *)range.end x];
    if (self.disjointSelection) {
        return @[[FixtureSelectionRect withRect:CGRectMake(first, 8, 10, 15)],
                 [FixtureSelectionRect withRect:CGRectMake(last - 10, 30, 10, 15)]];
    }
    if (self.sameBandGap) {
        return @[[FixtureSelectionRect withRect:CGRectMake(last - 10, 8, 10, 15)],
                 [FixtureSelectionRect withRect:CGRectMake(first, 8, 10, 15)]];
    }
    if (self.unorderedBand) {
        // The middle bridge arrives last. Null and zero-width markers are
        // still ignored by the existing geometry validity policy.
        return @[[FixtureSelectionRect withRect:CGRectMake(first, 8, 10, 15)],
                 [FixtureSelectionRect withRect:CGRectNull],
                 [FixtureSelectionRect withRect:CGRectMake(first + 20, 8, last - first - 20, 15)],
                 [FixtureSelectionRect withRect:CGRectMake(first + 10, 8, 0, 15)],
                 [FixtureSelectionRect withRect:CGRectMake(first + 10, 8, 10, 15)]];
    }
    return @[[FixtureSelectionRect withRect:CGRectMake(first, 8, last - first, 15)]];
}
@end

// Count only the owned interaction's layouts, not text-field caret queries
// that UIKit itself may perform while constructing or laying out a field.
@interface FixtureInteraction : UITextSelectionDisplayInteraction
@property (nonatomic) NSUInteger managedLayouts;
@end
@implementation FixtureInteraction
- (void)layoutManagedSubviews {
    self.managedLayouts++;
    [super layoutManagedSubviews];
}
@end

@interface FixtureContainerDelegate : NSObject
@property (nonatomic, weak, nullable) UIView *containerView;
@property (nonatomic) NSUInteger calls;
@property (nonatomic) BOOL requestNestedLayout;
@property (nonatomic) BOOL removeDuringQuery;
- (nullable UIView *)selectionContainerViewBelowTextForSelectionDisplayInteraction:(UITextSelectionDisplayInteraction *)interaction;
@end
@implementation FixtureContainerDelegate
- (UIView *)selectionContainerViewBelowTextForSelectionDisplayInteraction:(UITextSelectionDisplayInteraction *)interaction {
    self.calls++;
    if (self.requestNestedLayout) {
        self.requestNestedLayout = NO;
        [interaction layoutManagedSubviews];
    }
    if (self.removeDuringQuery) {
        self.removeDuringQuery = NO;
        [interaction.view removeInteraction:interaction];
    }
    return self.containerView;
}
@end

static void runMainQueue(void) {
    // A sentinel after the requests verifies they have actually had a chance
    // to execute. The deadline bounds failure on a non-running main queue.
    __block BOOL drained = NO;
    dispatch_async(dispatch_get_main_queue(), ^{ drained = YES; });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1.0];
    while (!drained && [deadline timeIntervalSinceNow] > 0) {
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:deadline];
    }
    assert(drained);
}

static void verifyDelegatedContainers(UIView *host, FixtureTextField *input) {
    // The delegate provides a sibling below the text input view. Use offsets
    // which make parent-local geometry observably different from the host.
    UIView *first = [[UIView alloc] initWithFrame:CGRectMake(5, 10, 200, 125)];
    UIView *second = [[UIView alloc] initWithFrame:CGRectMake(15, 20, 200, 125)];
    [host insertSubview:first belowSubview:input];
    [host insertSubview:second belowSubview:input];
    FixtureContainerDelegate *delegate = [[FixtureContainerDelegate alloc] init];
    delegate.containerView = first;
    FixtureInteraction *interaction = [[FixtureInteraction alloc] initWithTextInput:input delegate:(id)delegate];
    UIView *cursor = [[UIView alloc] init];
    UIView *highlight = [[UIView alloc] init];
    UIView *leading = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 6, 8)];
    UIView *trailing = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 6, 8)];
    interaction.cursorView = cursor;
    interaction.highlightView = highlight;
    interaction.handleViews = @[leading, trailing];
    input.fixtureRange = [FixtureRange from:10 to:10];
    [host addInteraction:interaction];
    delegate.requestNestedLayout = YES;
    NSUInteger callsBefore = delegate.calls;
    [interaction layoutManagedSubviews];
    assert(delegate.calls == callsBefore + 1 && interaction.view == host);
    assert(cursor.superview == first && !cursor.hidden);
    assert(CGRectEqualToRect(cursor.frame, CGRectMake(25, 28, 2, 15)));

    input.fixtureRange = [FixtureRange from:10 to:50];
    [interaction layoutManagedSubviews];
    assert(highlight.superview == first && leading.superview == first && trailing.superview == first);
    assert(!highlight.hidden && !leading.hidden && !trailing.hidden && cursor.hidden);
    assert(CGRectEqualToRect(highlight.frame, CGRectMake(25, 28, 40, 15)));
    assert(CGPointEqualToPoint(leading.center, CGPointMake(26, 43)));
    assert(CGPointEqualToPoint(trailing.center, CGPointMake(66, 43)));

    interaction.activated = NO;
    assert(highlight.hidden && leading.hidden && trailing.hidden);
    interaction.activated = YES;
    [interaction layoutManagedSubviews];
    assert(!highlight.hidden && highlight.superview == first);

    // Replacement detaches from the delegated parent rather than the host.
    UIView *replacement = [[UIView alloc] init];
    interaction.highlightView = replacement;
    [interaction layoutManagedSubviews];
    assert(highlight.superview == nil && replacement.superview == first && !replacement.hidden);

    // Changing delegate containers migrates only our currently parented views.
    delegate.containerView = second;
    [interaction layoutManagedSubviews];
    assert(first.subviews.count == 0 && replacement.superview == second);
    assert(leading.superview == second && trailing.superview == second && cursor.superview == nil);
    assert(CGRectEqualToRect(replacement.frame, CGRectMake(15, 18, 40, 15)));
    assert(CGPointEqualToPoint(leading.center, CGPointMake(16, 33)));
    assert(CGPointEqualToPoint(trailing.center, CGPointMake(56, 33)));

    // A disconnected container or one of the managed views is invalid. No
    // cross-hierarchy transfer or cyclic subview attachment may occur.
    UIView *invalid = [[UIView alloc] init];
    delegate.containerView = invalid;
    [interaction layoutManagedSubviews];
    assert(invalid.subviews.count == 0 && replacement.hidden && leading.hidden && trailing.hidden);
    delegate.containerView = replacement;
    [interaction layoutManagedSubviews];
    assert(replacement.subviews.count == 0 && replacement.hidden && leading.hidden && trailing.hidden);

    // Returning nil restores the existing host-parent fallback.
    delegate.containerView = nil;
    [interaction layoutManagedSubviews];
    assert(second.subviews.count == 0 && replacement.superview == host && !replacement.hidden);
    assert(CGRectEqualToRect(replacement.frame, CGRectMake(30, 38, 40, 15)));

    UIView *independent = [[UIView alloc] init];
    [independent addSubview:replacement];
    replacement.hidden = NO;
    delegate.containerView = first;
    [interaction layoutManagedSubviews];
    assert(replacement.superview == independent && !replacement.hidden);
    assert(leading.superview == first && trailing.superview == first);

    // If the delegate removes its own interaction during the query, neither
    // the old nor the requested container may acquire stale selection views.
    delegate.containerView = second;
    delegate.removeDuringQuery = YES;
    [interaction layoutManagedSubviews];
    runMainQueue();
    assert(interaction.view == nil && first.subviews.count == 0 && second.subviews.count == 0);
    assert(replacement.superview == independent && !replacement.hidden);
    assert(leading.superview == nil && trailing.superview == nil && cursor.superview == nil);
    [first removeFromSuperview];
    [second removeFromSuperview];
    puts("UIKIT_SELECTION_CONTAINER_PASS caret=translated range=translated migration=clean fallback=host invalid=quiet reentrant=stopped ownership=preserved");
}

static void verifyDelegatedOwnerDestruction(UIWindow *window) {
    // A delegated sibling can remain alive when the actual interaction host
    // is destroyed. Its managed caret must not remain attached.
    UIView *below = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 180, 90)];
    [window addSubview:below];
    UIView *retainedCursor = [[UIView alloc] init];
    __weak FixtureInteraction *releasedInteraction;
    @autoreleasepool {
        UIView *host = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 180, 90)];
        FixtureTextField *input = [[FixtureTextField alloc] initWithFrame:host.bounds];
        [window addSubview:host];
        [host addSubview:input];
        input.fixtureSelectionEnabled = YES;
        input.fixtureRange = [FixtureRange from:10 to:10];
        __attribute__((objc_precise_lifetime)) FixtureContainerDelegate *delegate = [[FixtureContainerDelegate alloc] init];
        delegate.containerView = below;
        FixtureInteraction *interaction = [[FixtureInteraction alloc] initWithTextInput:input delegate:(id)delegate];
        releasedInteraction = interaction;
        interaction.cursorView = retainedCursor;
        [host addInteraction:interaction];
        [interaction layoutManagedSubviews];
        assert(retainedCursor.superview == below && !retainedCursor.hidden);
        [host removeFromSuperview];
    }
    assert(releasedInteraction == nil && retainedCursor.superview == nil);
    [below removeFromSuperview];
    puts("UIKIT_SELECTION_CONTAINER_LIFETIME_PASS owner=released delegatedCaret=detached");
}

int main(void) {
    @autoreleasepool {
        // The public UIView rectangle conversion is documented for views in
        // the same UIWindow. An owned, hidden window suffices; no appearance,
        // keyboard, actual selection gesture, or active scene is needed.
        UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 240, 150)];
        UIView *host = [[UIView alloc] initWithFrame:window.bounds];
        FixtureTextField *input = [[FixtureTextField alloc] initWithFrame:CGRectMake(20, 30, 180, 90)];
        [window addSubview:host];
        [host addSubview:input];
        assert(host.window == window && input.window == window);
        input.fixtureSelectionEnabled = YES;
        input.fixtureRange = [FixtureRange from:10 to:10];

        FixtureInteraction *interaction =
            [[FixtureInteraction alloc] initWithTextInput:input delegate:nil];
        UIView *cursor = [[UIView alloc] init];
        UIView *highlight = [[UIView alloc] init];
        UIView *leading = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 6, 8)];
        UIView *trailing = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 6, 8)];
        interaction.cursorView = cursor;
        interaction.highlightView = highlight;
        interaction.handleViews = @[leading, trailing];
        [host addInteraction:interaction];
        [interaction layoutManagedSubviews];
        assert(interaction.view == host && cursor.superview == host);
        assert(!cursor.hidden && highlight.hidden && leading.hidden && trailing.hidden);
        assert(CGRectEqualToRect(cursor.frame, CGRectMake(30, 38, 2, 15)));

        // Two requests while pending are one layout. Any older request from
        // attaching is invalidated by the direct layout above.
        input.fixtureRange = [FixtureRange from:22 to:22];
        interaction.managedLayouts = 0;
        [interaction setNeedsSelectionUpdate];
        [interaction setNeedsSelectionUpdate];
        runMainQueue();
        assert(interaction.managedLayouts == 1);
        assert(CGRectEqualToRect(cursor.frame, CGRectMake(42, 38, 2, 15)));

        // Range-based highlight and handles use the text-input coordinate view,
        // converted to the interaction's ancestor host.
        input.fixtureRange = [FixtureRange from:10 to:50];
        [interaction layoutManagedSubviews];
        assert(cursor.hidden && !highlight.hidden && !leading.hidden && !trailing.hidden);
        assert(CGRectEqualToRect(highlight.frame, CGRectMake(30, 38, 40, 15)));
        assert(CGPointEqualToPoint(leading.center, CGPointMake(31, 53)));
        assert(CGPointEqualToPoint(trailing.center, CGPointMake(71, 53)));
        assert(CGSizeEqualToSize(leading.bounds.size, CGSizeMake(6, 8)));

        // An out-of-order same-line band must merge to the same highlight.
        input.unorderedBand = YES;
        [interaction layoutManagedSubviews];
        assert(!highlight.hidden && CGRectEqualToRect(highlight.frame, CGRectMake(30, 38, 40, 15)));
        input.unorderedBand = NO;
        // A genuine horizontal gap remains hidden after sorting.
        input.sameBandGap = YES;
        [interaction layoutManagedSubviews];
        assert(highlight.hidden && !leading.hidden && !trailing.hidden);
        input.sameBandGap = NO;
        // The adapter must not paint an inaccurate disjoint selection box.
        input.disjointSelection = YES;
        [interaction layoutManagedSubviews];
        assert(highlight.hidden && !leading.hidden && !trailing.hidden);
        input.disjointSelection = NO;

        // Invalid geometry or no selection must not leave the old UI visible.
        input.fixtureRange = [FixtureRange from:10 to:10];
        input.invalidCaret = YES;
        [interaction layoutManagedSubviews];
        assert(cursor.hidden && highlight.hidden && leading.hidden && trailing.hidden);
        input.invalidCaret = NO;
        input.fixtureRange = nil;
        [interaction layoutManagedSubviews];
        assert(cursor.hidden && highlight.hidden && leading.hidden && trailing.hidden);

        // Deactivation cancels a queued update; reactivation samples anew.
        input.fixtureRange = [FixtureRange from:40 to:40];
        interaction.managedLayouts = 0;
        [interaction setNeedsSelectionUpdate];
        interaction.activated = NO;
        runMainQueue();
        assert(interaction.managedLayouts == 0 && cursor.hidden);
        interaction.activated = YES;
        runMainQueue();
        assert(interaction.managedLayouts == 1 && !cursor.hidden);

        UIView *replacement = [[UIView alloc] init];
        interaction.cursorView = replacement;
        [interaction layoutManagedSubviews];
        assert(cursor.superview == nil && replacement.superview == host && !replacement.hidden);

        // Do not steal or detach a caller's independently reparented view.
        UIView *other = [[UIView alloc] init];
        [other addSubview:replacement];
        [interaction setNeedsSelectionUpdate];
        interaction.managedLayouts = 0;
        [host removeInteraction:interaction];
        runMainQueue();
        assert(interaction.view == nil && interaction.managedLayouts == 0);
        assert(replacement.superview == other);
        assert(highlight.superview == nil && leading.superview == nil && trailing.superview == nil);
        assert(host.window == window && input.window == window);
        verifyDelegatedContainers(host, input);
        verifyDelegatedOwnerDestruction(window);
        input.fixtureSelectionEnabled = NO;
        input.fixtureRange = nil;
        puts("UIKIT_SELECTION_GEOMETRY_PASS caret=translated range=translated coalesced=1 invalid=hidden detached=clean");
        puts("UIKIT_SELECTION_BAND_PASS unordered=merged sameBandGap=hidden multiline=hidden");
    }
    return 0;
}
