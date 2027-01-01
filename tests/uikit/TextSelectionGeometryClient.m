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
// geometry. This avoids dependence on fonts, responder state, or an active app.
@interface FixtureTextField : UITextField
@property (nonatomic, strong) UITextRange *fixtureRange;
@property (nonatomic) NSUInteger caretReads;
@property (nonatomic) BOOL disjointSelection;
@property (nonatomic) BOOL invalidCaret;
@end
@implementation FixtureTextField
- (UITextRange *)selectedTextRange { return self.fixtureRange; }
- (void)setSelectedTextRange:(UITextRange *)range { self.fixtureRange = range; }
- (UIView *)textInputView { return self; }
- (CGRect)caretRectForPosition:(UITextPosition *)position {
    self.caretReads++;
    if (self.invalidCaret) {
        return CGRectNull;
    }
    CGFloat x = [(FixturePosition *)position x];
    return CGRectMake(x, 8, 2, 15);
}
- (NSArray<UITextSelectionRect *> *)selectionRectsForRange:(UITextRange *)range {
    CGFloat first = [(FixturePosition *)range.start x];
    CGFloat last = [(FixturePosition *)range.end x];
    if (self.disjointSelection) {
        return @[[FixtureSelectionRect withRect:CGRectMake(first, 8, 10, 15)],
                 [FixtureSelectionRect withRect:CGRectMake(last - 10, 30, 10, 15)]];
    }
    return @[[FixtureSelectionRect withRect:CGRectMake(first, 8, last - first, 15)]];
}
@end

static void runMainQueue(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
}

int main(void) {
    @autoreleasepool {
        UIView *host = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 240, 150)];
        FixtureTextField *input = [[FixtureTextField alloc] initWithFrame:CGRectMake(20, 30, 180, 90)];
        [host addSubview:input];
        input.fixtureRange = [FixtureRange from:10 to:10];

        UITextSelectionDisplayInteraction *interaction =
            [[UITextSelectionDisplayInteraction alloc] initWithTextInput:input delegate:nil];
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
        input.caretReads = 0;
        [interaction setNeedsSelectionUpdate];
        [interaction setNeedsSelectionUpdate];
        runMainQueue();
        assert(input.caretReads == 1);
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
        input.caretReads = 0;
        [interaction setNeedsSelectionUpdate];
        interaction.activated = NO;
        runMainQueue();
        assert(input.caretReads == 0 && cursor.hidden);
        interaction.activated = YES;
        runMainQueue();
        assert(input.caretReads == 1 && !cursor.hidden);

        UIView *replacement = [[UIView alloc] init];
        interaction.cursorView = replacement;
        [interaction layoutManagedSubviews];
        assert(cursor.superview == nil && replacement.superview == host && !replacement.hidden);

        // Do not steal or detach a caller's independently reparented view.
        UIView *other = [[UIView alloc] init];
        [other addSubview:replacement];
        [interaction setNeedsSelectionUpdate];
        input.caretReads = 0;
        [host removeInteraction:interaction];
        runMainQueue();
        assert(interaction.view == nil && input.caretReads == 0);
        assert(replacement.superview == other);
        assert(highlight.superview == nil && leading.superview == nil && trailing.superview == nil);
        puts("UIKIT_SELECTION_GEOMETRY_PASS caret=translated range=translated coalesced=1 invalid=hidden detached=clean");
    }
    return 0;
}
