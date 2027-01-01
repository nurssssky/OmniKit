#import "OwnedSymbolViewController.h"
#import "SymbolFallbackPlan.h"
#import <QuartzCore/QuartzCore.h>

@interface OMKOwnedSymbolViewController ()
@property (nonatomic, strong) UIImageView *currentImageView;
@property (nonatomic, strong) UIImageView *previousImageView;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic) OMKSymbolEffectPlan plan;
@property (nonatomic) CFTimeInterval startedAt;
@property (nonatomic) BOOL filled;
@end

@implementation OMKOwnedSymbolViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.title = @"Public symbol fallback";

    UIView *iconContainer = [[UIView alloc] init];
    self.previousImageView = [[UIImageView alloc] init];
    self.currentImageView = [[UIImageView alloc] initWithImage:[self symbolFilled:NO]];
    for (UIImageView *imageView in @[self.previousImageView, self.currentImageView]) {
        imageView.tintColor = UIColor.systemBlueColor;
        imageView.contentMode = UIViewContentModeScaleAspectFit;
        imageView.translatesAutoresizingMaskIntoConstraints = NO;
        imageView.isAccessibilityElement = NO;
        [iconContainer addSubview:imageView];
        [NSLayoutConstraint activateConstraints:@[
            [imageView.centerXAnchor constraintEqualToAnchor:iconContainer.centerXAnchor],
            [imageView.centerYAnchor constraintEqualToAnchor:iconContainer.centerYAnchor],
            [imageView.widthAnchor constraintEqualToConstant:88],
            [imageView.heightAnchor constraintEqualToConstant:88],
        ]];
    }
    [iconContainer.heightAnchor constraintEqualToConstant:132].active = YES;
    self.previousImageView.alpha = 0;

    UILabel *label = [[UILabel alloc] init];
    label.text = @"iOS 16 UIKit approximation using live symbol images";
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.adjustsFontForContentSizeCategory = YES;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        label, iconContainer,
        [self button:@"Pulse continuously" action:@selector(pulse:)],
        [self button:@"Bounce twice" action:@selector(bounce:)],
        [self button:@"Replace with crossfade" action:@selector(replace:)],
        [self button:@"Stop" action:@selector(stop:)],
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:24],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-24],
        [stack.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
    ]];
}

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return button;
}

- (UIImage *)symbolFilled:(BOOL)filled {
    UIImageSymbolConfiguration *configuration =
        [UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightMedium];
    return [UIImage systemImageNamed:filled ? @"bell.fill" : @"bell"
                   withConfiguration:configuration];
}

- (void)pulse:(UIButton *)sender {
    [self start:(OMKSymbolEffectPlan){OMKSymbolPulse, 1, 0, false} replacement:nil];
}

- (void)bounce:(UIButton *)sender {
    [self start:(OMKSymbolEffectPlan){OMKSymbolBounce, 1.5, 2, false} replacement:nil];
}

- (void)replace:(UIButton *)sender {
    UIImage *next = [self symbolFilled:!self.filled];
    if (!next) {
        return;
    }
    self.filled = !self.filled;
    [self start:(OMKSymbolEffectPlan){OMKSymbolReplace, 1, 1, false} replacement:next];
}

- (void)stop:(UIButton *)sender {
    [self settle];
}

- (void)start:(OMKSymbolEffectPlan)plan replacement:(UIImage *)replacement {
    [self settle];
    if (replacement) {
        self.previousImageView.image = self.currentImageView.image;
        self.currentImageView.image = replacement;
    }
    self.plan = plan;
    self.startedAt = CACurrentMediaTime();
    if ([self applyElapsed:0]) {
        [self settle];
        return;
    }
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Returns YES when the effect must settle. Sampling on each display refresh
// keeps time-based animation correct when the run loop skips frames.
- (BOOL)applyElapsed:(CFTimeInterval)elapsed {
    OMKSymbolEffectPlan plan = self.plan;
    plan.reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    OMKSymbolEffectFrame frame;
    if (!OMKSymbolSample(plan, elapsed, &frame)) {
        return YES;
    }
    self.currentImageView.alpha = frame.opacity;
    self.currentImageView.transform = CGAffineTransformMakeScale(frame.scale, frame.scale);
    self.previousImageView.alpha = frame.previousOpacity;
    return frame.finished;
}

- (void)tick:(CADisplayLink *)displayLink {
    if ([self applyElapsed:MAX(0.0, displayLink.timestamp - self.startedAt)]) {
        [self settle];
    }
}

- (void)settle {
    [self.displayLink invalidate];
    self.displayLink = nil;
    self.currentImageView.alpha = 1;
    self.currentImageView.transform = CGAffineTransformIdentity;
    self.previousImageView.alpha = 0;
    self.previousImageView.image = nil;
}

- (void)viewWillDisappear:(BOOL)animated {
    [self settle];
    [super viewWillDisappear:animated];
}

@end
