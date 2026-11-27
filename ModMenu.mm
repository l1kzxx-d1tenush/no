#import "ModMenu.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include "GameCore.h"

#pragma mark - helpers

static NSUserDefaults *Defs(void) { return [NSUserDefaults standardUserDefaults]; }
static float DefF(NSString *k, float d) { id v = [Defs() objectForKey:k]; return v ? [v floatValue] : d; }

static void LoadConfig(void) {
    MMConfig *c = MMGetConfig();
    c->autoSprint = [Defs() boolForKey:@"mm.sprint"];
    c->hitboxOn   = [Defs() boolForKey:@"mm.hitbox"];
    c->noHurtCam  = [Defs() boolForKey:@"mm.nohurt"];
    c->up    = DefF(@"mm.up",    0.30f);
    c->down  = DefF(@"mm.down",  0.30f);
    c->left  = DefF(@"mm.left",  0.30f);
    c->right = DefF(@"mm.right", 0.30f);
    c->front = DefF(@"mm.front", 0.30f);
    c->back  = DefF(@"mm.back",  0.30f);
}

static const unsigned kSwatches[8] = { 0x34D87A, 0x3AA0FF, 0xA55BFF, 0xFF5BA7, 0xFF4D4D, 0xFF9F3A, 0xFFD83A, 0x35E0E0 };

static UIColor *HexColor(unsigned h) {
    return [UIColor colorWithRed:((h >> 16) & 255) / 255.0 green:((h >> 8) & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1];
}
static UIColor *White(CGFloat a) { return [UIColor colorWithWhite:1 alpha:a]; }

static BOOL SameColor(UIColor *a, UIColor *b) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 0, r2 = 0, g2 = 0, b2 = 0, a2 = 0;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return fabs(r1 - r2) < 0.012 && fabs(g1 - g2) < 0.012 && fabs(b1 - b2) < 0.012;
}

static UIFont *MMFont(CGFloat size, UIFontWeight weight) {
    UIFont *f = [UIFont systemFontOfSize:size weight:weight];
    if (@available(iOS 13.0, *)) {
        UIFontDescriptor *d = [f.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (d) f = [UIFont fontWithDescriptor:d size:size];
    }
    return f;
}

static void MMHaptic(void) {
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [g impactOccurred];
}

#pragma mark - MMToggle (spring pill switch)

@interface MMToggle : UIControl
@property (nonatomic) BOOL on;
@property (nonatomic, strong) UIColor *accent;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

@implementation MMToggle {
    UIView *_track;
    UIView *_knob;
}

- (instancetype)initWithFrame:(CGRect)frame {
    frame.size = CGSizeMake(52, 32);
    if (!(self = [super initWithFrame:frame])) return nil;
    _accent = HexColor(kSwatches[0]);
    _track = [[UIView alloc] initWithFrame:self.bounds];
    _track.layer.cornerRadius = 16;
    _track.userInteractionEnabled = NO;
    [self addSubview:_track];
    _knob = [[UIView alloc] initWithFrame:CGRectMake(3, 3, 26, 26)];
    _knob.backgroundColor = [UIColor whiteColor];
    _knob.layer.cornerRadius = 13;
    _knob.layer.shadowColor = [UIColor blackColor].CGColor;
    _knob.layer.shadowOpacity = 0.35;
    _knob.layer.shadowRadius = 3;
    _knob.layer.shadowOffset = CGSizeMake(0, 1.5);
    _knob.userInteractionEnabled = NO;
    [self addSubview:_knob];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [self applyState];
    return self;
}

- (void)applyState {
    _track.backgroundColor = _on ? _accent : White(0.16);
    _knob.frame = CGRectMake(_on ? 23 : 3, 3, 26, 26);
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent;
    [self applyState];
}

- (void)setOn:(BOOL)on {
    [self setOn:on animated:NO];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    if (animated) {
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.9
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self applyState]; } completion:nil];
    } else {
        [self applyState];
    }
}

- (void)tapped {
    [self setOn:!_on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

@end

#pragma mark - MMSlider (glow knob slider)

@interface MMSlider : UIControl
@property (nonatomic) float minimumValue;
@property (nonatomic) float maximumValue;
@property (nonatomic) float value;
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic, strong) UIColor *fixedColor;
@end

@implementation MMSlider {
    UIView *_track;
    UIView *_fill;
    UIView *_knob;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _minimumValue = 0;
    _maximumValue = 1;
    _value = 0;
    _accent = HexColor(kSwatches[0]);
    _track = [[UIView alloc] init];
    _track.backgroundColor = White(0.14);
    _track.layer.cornerRadius = 3;
    _track.userInteractionEnabled = NO;
    [self addSubview:_track];
    _fill = [[UIView alloc] init];
    _fill.layer.cornerRadius = 3;
    _fill.userInteractionEnabled = NO;
    [self addSubview:_fill];
    _knob = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
    _knob.backgroundColor = [UIColor whiteColor];
    _knob.layer.cornerRadius = 11;
    _knob.layer.shadowOpacity = 0.55;
    _knob.layer.shadowRadius = 6;
    _knob.layer.shadowOffset = CGSizeMake(0, 1);
    _knob.userInteractionEnabled = NO;
    [self addSubview:_knob];
    [self refreshColors];
    return self;
}

- (void)refreshColors {
    UIColor *c = _fixedColor ? _fixedColor : _accent;
    _fill.backgroundColor = c;
    _knob.layer.shadowColor = c.CGColor;
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent;
    [self refreshColors];
}

- (void)setFixedColor:(UIColor *)fixedColor {
    _fixedColor = fixedColor;
    [self refreshColors];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _track.frame = CGRectMake(11, h / 2 - 3, MAX(0, w - 22), 6);
    [self updateKnob];
}

- (CGFloat)fraction {
    float span = _maximumValue - _minimumValue;
    if (span <= 0) return 0;
    return (CGFloat)((_value - _minimumValue) / span);
}

- (void)updateKnob {
    CGFloat h = self.bounds.size.height;
    CGFloat tw = _track.frame.size.width;
    CGFloat f = [self fraction];
    _knob.center = CGPointMake(_track.frame.origin.x + tw * f, h / 2);
    _fill.frame = CGRectMake(_track.frame.origin.x, h / 2 - 3, tw * f, 6);
}

- (void)setValue:(float)v {
    v = MAX(_minimumValue, MIN(_maximumValue, v));
    _value = v;
    [self updateKnob];
}

- (void)moveToTouch:(UITouch *)t {
    CGPoint p = [t locationInView:self];
    CGFloat tw = _track.frame.size.width;
    if (tw <= 0) return;
    CGFloat f = (p.x - _track.frame.origin.x) / tw;
    f = MAX(0, MIN(1, f));
    [self setValue:_minimumValue + (float)f * (_maximumValue - _minimumValue)];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)popKnob:(BOOL)up {
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self->_knob.transform = up ? CGAffineTransformMakeScale(1.32, 1.32) : CGAffineTransformIdentity;
    } completion:nil];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self popKnob:YES];
    [self moveToTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self moveToTouch:touch];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self popKnob:NO];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    [self popKnob:NO];
}

@end

#pragma mark - MMPanel

@interface MMPanel : UIView
- (void)open;
- (void)close;
@end

@implementation MMPanel {
    CGSize _size;
    CGFloat _railW;
    UIView *_card;
    CAGradientLayer *_glowA;
    CAGradientLayer *_glowB;
    UIView *_pill;
    UILabel *_brand;
    UILabel *_status;
    UILabel *_pageTitle;
    UIButton *_closeBtn;
    UIView *_ring;
    NSMutableArray<UIButton *> *_tabs;
    NSMutableArray<UIScrollView *> *_pages;
    NSMutableArray<NSMutableArray<UIView *> *> *_rows;
    NSMutableArray<MMToggle *> *_toggles;
    NSMutableArray<MMSlider *> *_sliders;
    NSMutableArray<UIView *> *_swatches;
    NSMutableDictionary<NSNumber *, UILabel *> *_valueLabels;
    MMSlider *_sr;
    MMSlider *_sg;
    MMSlider *_sb;
    UIColor *_accent;
    NSInteger _page;
    NSInteger _token;
    BOOL _rainbow;
    CGFloat _hue;
    CADisplayLink *_link;
    NSTimer *_statusTimer;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _size = frame.size;
    _railW = 136;
    _tabs = [NSMutableArray array];
    _pages = [NSMutableArray array];
    _rows = [NSMutableArray array];
    _toggles = [NSMutableArray array];
    _sliders = [NSMutableArray array];
    _swatches = [NSMutableArray array];
    _valueLabels = [NSMutableDictionary dictionary];
    _rainbow = [Defs() boolForKey:@"mm.rainbow"];
    _page = 0;
    _hue = 0;
    if ([Defs() objectForKey:@"mm.r"]) {
        _accent = [UIColor colorWithRed:DefF(@"mm.r", 0.2f) green:DefF(@"mm.g", 0.85f) blue:DefF(@"mm.b", 0.45f) alpha:1];
    } else {
        _accent = HexColor(kSwatches[0]);
    }

    self.backgroundColor = [UIColor clearColor];
    self.layer.shadowColor = _accent.CGColor;
    self.layer.shadowOpacity = 0.35;
    self.layer.shadowRadius = 26;
    self.layer.shadowOffset = CGSizeMake(0, 10);
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:24].CGPath;

    _card = [[UIView alloc] initWithFrame:self.bounds];
    _card.backgroundColor = [UIColor colorWithRed:0.055 green:0.058 blue:0.078 alpha:0.97];
    _card.layer.cornerRadius = 24;
    _card.clipsToBounds = YES;
    _card.layer.borderWidth = 1;
    _card.layer.borderColor = White(0.09).CGColor;
    [self addSubview:_card];

    // ambient glows (drift slowly while the menu is open)
    _glowA = [CAGradientLayer layer];
    _glowA.type = kCAGradientLayerRadial;
    _glowA.startPoint = CGPointMake(0.5, 0.5);
    _glowA.endPoint = CGPointMake(1.0, 1.0);
    _glowA.frame = CGRectMake(-100, -120, 320, 320);
    [_card.layer addSublayer:_glowA];
    _glowB = [CAGradientLayer layer];
    _glowB.type = kCAGradientLayerRadial;
    _glowB.startPoint = CGPointMake(0.5, 0.5);
    _glowB.endPoint = CGPointMake(1.0, 1.0);
    _glowB.frame = CGRectMake(_size.width - 220, _size.height - 200, 320, 320);
    [_card.layer addSublayer:_glowB];

    [self buildChrome];
    [self buildPages];
    [self setSlidersFromColor:_accent];
    [self applyAccent:_accent animated:NO];
    [self updateRing:NO];
    [self selectPage:0 animated:NO];
    return self;
}

#pragma mark build

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color frame:(CGRect)frame {
    UILabel *l = [[UILabel alloc] initWithFrame:frame];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    return l;
}

- (NSAttributedString *)brandStringWithColor:(UIColor *)color {
    return [[NSAttributedString alloc] initWithString:@"MOD MENU"
                                           attributes:@{ NSKernAttributeName: @1.6,
                                                         NSFontAttributeName: MMFont(14, UIFontWeightHeavy),
                                                         NSForegroundColorAttributeName: color }];
}

- (void)buildChrome {
    // left rail
    UIView *rail = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _railW, _size.height)];
    rail.backgroundColor = White(0.035);
    [_card addSubview:rail];
    UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(_railW - 0.5, 0, 0.5, _size.height)];
    sep.backgroundColor = White(0.07);
    [_card addSubview:sep];

    // drag strip (whole top edge)
    UIView *drag = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _size.width, 58)];
    [drag addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];
    [_card addSubview:drag];

    _brand = [self labelWithText:nil font:MMFont(14, UIFontWeightHeavy) color:_accent frame:CGRectMake(18, 15, _railW - 24, 20)];
    _brand.attributedText = [self brandStringWithColor:_accent];
    [_card addSubview:_brand];
    UILabel *sub = [self labelWithText:@"Minecraft PE 1.1.5" font:MMFont(10, UIFontWeightMedium) color:White(0.42) frame:CGRectMake(18, 35, _railW - 24, 14)];
    [_card addSubview:sub];

    // tabs + sliding pill
    NSArray<NSString *> *titles = @[@"Основное", @"Хитбокс", @"Стиль"];
    _pill = [[UIView alloc] initWithFrame:CGRectMake(10, 76, _railW - 20, 42)];
    _pill.layer.cornerRadius = 14;
    [_card addSubview:_pill];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(10, 76 + i * 46, _railW - 20, 42);
        b.tag = i;
        b.titleLabel.font = MMFont(14, UIFontWeightSemibold);
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 0);
        [b setTitle:titles[i] forState:UIControlStateNormal];
        [b setTitleColor:White(0.5) forState:UIControlStateNormal];
        [b addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:b];
        [_tabs addObject:b];
    }

    _status = [self labelWithText:@"" font:MMFont(9, UIFontWeightMedium) color:White(0.35) frame:CGRectMake(14, _size.height - 42, _railW - 22, 32)];
    _status.numberOfLines = 3;
    [_card addSubview:_status];

    // header
    _pageTitle = [self labelWithText:@"" font:MMFont(22, UIFontWeightBold) color:[UIColor whiteColor]
                               frame:CGRectMake(_railW + 20, 13, _size.width - _railW - 80, 30)];
    [_card addSubview:_pageTitle];
    _closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _closeBtn.frame = CGRectMake(_size.width - 46, 13, 32, 32);
    _closeBtn.backgroundColor = White(0.09);
    _closeBtn.layer.cornerRadius = 16;
    _closeBtn.titleLabel.font = MMFont(14, UIFontWeightBold);
    [_closeBtn setTitle:@"\u2715" forState:UIControlStateNormal];
    [_closeBtn setTitleColor:White(0.85) forState:UIControlStateNormal];
    [_closeBtn addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_closeBtn];
}

- (CGFloat)rowWidth {
    return _size.width - _railW - 40;
}

- (UIView *)cardAtY:(CGFloat)y height:(CGFloat)h page:(NSInteger)p {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(20, y, [self rowWidth], h)];
    v.backgroundColor = White(0.06);
    v.layer.cornerRadius = 16;
    v.layer.borderWidth = 1;
    v.layer.borderColor = White(0.05).CGColor;
    [_pages[p] addSubview:v];
    [_rows[p] addObject:v];
    return v;
}

- (CGFloat)captionRow:(NSString *)text page:(NSInteger)p y:(CGFloat)y {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(26, y + 2, [self rowWidth] - 8, 14)];
    l.attributedText = [[NSAttributedString alloc] initWithString:text
                                                       attributes:@{ NSKernAttributeName: @1.2,
                                                                     NSFontAttributeName: MMFont(10, UIFontWeightBold),
                                                                     NSForegroundColorAttributeName: White(0.38) }];
    [_pages[p] addSubview:l];
    [_rows[p] addObject:l];
    return y + 24;
}

- (CGFloat)toggleRow:(NSString *)title sub:(NSString *)sub tag:(NSInteger)tag on:(BOOL)on page:(NSInteger)p y:(CGFloat)y {
    UIView *c = [self cardAtY:y height:62 page:p];
    CGFloat w = c.bounds.size.width;
    [c addSubview:[self labelWithText:title font:MMFont(15, UIFontWeightSemibold) color:[UIColor whiteColor] frame:CGRectMake(16, 11, w - 90, 20)]];
    [c addSubview:[self labelWithText:sub font:MMFont(11.5, UIFontWeightMedium) color:White(0.5) frame:CGRectMake(16, 33, w - 90, 16)]];
    MMToggle *sw = [[MMToggle alloc] initWithFrame:CGRectMake(w - 16 - 52, 15, 52, 32)];
    sw.tag = tag;
    sw.accent = _accent;
    [sw setOn:on animated:NO];
    [sw addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
    [c addSubview:sw];
    [_toggles addObject:sw];
    return y + 62 + 10;
}

- (CGFloat)sliderRow:(NSString *)title tag:(NSInteger)tag value:(float)v min:(float)mn max:(float)mx color:(UIColor *)fixed page:(NSInteger)p y:(CGFloat)y {
    UIView *c = [self cardAtY:y height:62 page:p];
    CGFloat w = c.bounds.size.width;
    [c addSubview:[self labelWithText:title font:MMFont(13.5, UIFontWeightSemibold) color:[UIColor whiteColor] frame:CGRectMake(16, 10, w - 100, 18)]];
    UILabel *val = [self labelWithText:[NSString stringWithFormat:@"%.2f", v]
                                  font:[UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold]
                                 color:White(0.75) frame:CGRectMake(w - 16 - 70, 10, 70, 18)];
    val.textAlignment = NSTextAlignmentRight;
    [c addSubview:val];
    _valueLabels[@(tag)] = val;
    MMSlider *s = [[MMSlider alloc] initWithFrame:CGRectMake(6, 30, w - 12, 28)];
    s.minimumValue = mn;
    s.maximumValue = mx;
    s.value = v;
    s.tag = tag;
    s.accent = _accent;
    if (fixed) s.fixedColor = fixed;
    [s addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [c addSubview:s];
    [_sliders addObject:s];
    if (tag == 20) _sr = s;
    if (tag == 21) _sg = s;
    if (tag == 22) _sb = s;
    return y + 62 + 10;
}

- (CGFloat)swatchRowOnPage:(NSInteger)p y:(CGFloat)y {
    UIView *c = [self cardAtY:y height:64 page:p];
    CGFloat w = c.bounds.size.width, d = 28, pad = 22;
    CGFloat gap = (w - 2 * pad - 8 * d) / 7;
    for (int i = 0; i < 8; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(pad + i * (d + gap), 18, d, d);
        b.backgroundColor = HexColor(kSwatches[i]);
        b.layer.cornerRadius = d / 2;
        b.tag = i;
        [b addTarget:self action:@selector(swatchTapped:) forControlEvents:UIControlEventTouchUpInside];
        [c addSubview:b];
        [_swatches addObject:b];
    }
    _ring = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 38, 38)];
    _ring.layer.cornerRadius = 19;
    _ring.layer.borderWidth = 2;
    _ring.layer.borderColor = [UIColor whiteColor].CGColor;
    _ring.userInteractionEnabled = NO;
    _ring.alpha = 0;
    [c addSubview:_ring];
    return y + 64 + 10;
}

- (void)buildPages {
    CGRect cr = CGRectMake(_railW, 58, _size.width - _railW, _size.height - 58);
    for (int p = 0; p < 3; p++) {
        UIScrollView *sv = [[UIScrollView alloc] initWithFrame:cr];
        sv.showsVerticalScrollIndicator = NO;
        sv.alwaysBounceVertical = YES;
        sv.delaysContentTouches = NO;
        [_card addSubview:sv];
        [_pages addObject:sv];
        [_rows addObject:[NSMutableArray array]];
    }
    MMConfig *c = MMGetConfig();
    CGFloat y = 4;

    // page 0 - main
    y = [self toggleRow:@"AutoSprint" sub:@"спринт при движении вперёд" tag:1 on:c->autoSprint page:0 y:y];
    y = [self toggleRow:@"No Hurt Cam" sub:@"без тряски камеры при ударе" tag:4 on:c->noHurtCam page:0 y:y];
    _pages[0].contentSize = CGSizeMake(cr.size.width, y + 12);

    // page 1 - hitbox
    y = 4;
    y = [self toggleRow:@"Hitbox" sub:@"расширить хитбоксы других игроков" tag:2 on:c->hitboxOn page:1 y:y];
    y = [self captionRow:@"РАСШИРЕНИЕ, БЛОКИ" page:1 y:y];
    y = [self sliderRow:@"Вверх" tag:10 value:c->up min:0 max:2 color:nil page:1 y:y];
    y = [self sliderRow:@"Вниз" tag:11 value:c->down min:0 max:2 color:nil page:1 y:y];
    y = [self sliderRow:@"Влево (X-)" tag:12 value:c->left min:0 max:2 color:nil page:1 y:y];
    y = [self sliderRow:@"Вправо (X+)" tag:13 value:c->right min:0 max:2 color:nil page:1 y:y];
    y = [self sliderRow:@"Вперёд (Z+)" tag:14 value:c->front min:0 max:2 color:nil page:1 y:y];
    y = [self sliderRow:@"Назад (Z-)" tag:15 value:c->back min:0 max:2 color:nil page:1 y:y];
    _pages[1].contentSize = CGSizeMake(cr.size.width, y + 12);

    // page 2 - style
    y = 4;
    y = [self captionRow:@"АКЦЕНТНЫЙ ЦВЕТ" page:2 y:y];
    y = [self swatchRowOnPage:2 y:y];
    y = [self sliderRow:@"Красный" tag:20 value:0 min:0 max:1 color:[UIColor colorWithRed:1.0 green:0.35 blue:0.35 alpha:1] page:2 y:y];
    y = [self sliderRow:@"Зелёный" tag:21 value:0 min:0 max:1 color:[UIColor colorWithRed:0.3 green:0.9 blue:0.45 alpha:1] page:2 y:y];
    y = [self sliderRow:@"Синий" tag:22 value:0 min:0 max:1 color:[UIColor colorWithRed:0.35 green:0.6 blue:1.0 alpha:1] page:2 y:y];
    y = [self toggleRow:@"Радуга" sub:@"плавная смена цвета" tag:3 on:_rainbow page:2 y:y];
    _pages[2].contentSize = CGSizeMake(cr.size.width, y + 12);
}

#pragma mark theme

- (void)setSlidersFromColor:(UIColor *)col {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [col getRed:&r green:&g blue:&b alpha:&a];
    _sr.value = (float)r;
    _sg.value = (float)g;
    _sb.value = (float)b;
    _valueLabels[@(20)].text = [NSString stringWithFormat:@"%.2f", r];
    _valueLabels[@(21)].text = [NSString stringWithFormat:@"%.2f", g];
    _valueLabels[@(22)].text = [NSString stringWithFormat:@"%.2f", b];
}

- (void)applyAccent:(UIColor *)col animated:(BOOL)animated {
    void (^apply)(void) = ^{
        self->_accent = col;
        self->_brand.attributedText = [self brandStringWithColor:col];
        self->_pill.backgroundColor = [col colorWithAlphaComponent:0.20];
        for (MMToggle *t in self->_toggles) t.accent = col;
        for (MMSlider *s in self->_sliders) s.accent = col;
    };
    if (animated) {
        [UIView animateWithDuration:0.3 animations:apply];
    } else {
        apply();
    }
    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    self.layer.shadowColor = col.CGColor;
    _glowA.colors = @[ (__bridge id)[col colorWithAlphaComponent:0.34].CGColor, (__bridge id)[col colorWithAlphaComponent:0.0].CGColor ];
    _glowB.colors = @[ (__bridge id)[col colorWithAlphaComponent:0.20].CGColor, (__bridge id)[col colorWithAlphaComponent:0.0].CGColor ];
    [CATransaction commit];
}

- (void)updateRing:(BOOL)animated {
    UIView *hit = nil;
    for (UIView *s in _swatches) {
        if (SameColor(s.backgroundColor, _accent)) { hit = s; break; }
    }
    void (^apply)(void) = ^{
        if (hit) {
            self->_ring.center = hit.center;
            self->_ring.alpha = 1;
        } else {
            self->_ring.alpha = 0;
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionBeginFromCurrentState animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)pulseAt:(UIView *)v {
    UIView *p = [[UIView alloc] initWithFrame:v.frame];
    p.layer.cornerRadius = v.bounds.size.width / 2;
    p.backgroundColor = [v.backgroundColor colorWithAlphaComponent:0.5];
    p.userInteractionEnabled = NO;
    [v.superview insertSubview:p belowSubview:v];
    [UIView animateWithDuration:0.55 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        p.transform = CGAffineTransformMakeScale(2.4, 2.4);
        p.alpha = 0;
    } completion:^(BOOL finished) {
        [p removeFromSuperview];
    }];
}

- (void)rainbowTick {
    _hue += 0.004;
    if (_hue > 1) _hue -= 1;
    [self applyAccent:[UIColor colorWithHue:_hue saturation:0.78 brightness:1 alpha:1] animated:NO];
}

- (void)refreshStatus {
    _status.text = [NSString stringWithUTF8String:MMStatusText()];
}

- (void)updateTimers {
    BOOL visible = (!self.hidden && self.superview != nil);
    if (_rainbow && visible) {
        if (!_link) {
            _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(rainbowTick)];
            _link.preferredFramesPerSecond = 20;
            [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    } else {
        [_link invalidate];
        _link = nil;
    }
    if (visible) {
        if (!_statusTimer) {
            _statusTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(refreshStatus) userInfo:nil repeats:YES];
        }
    } else {
        [_statusTimer invalidate];
        _statusTimer = nil;
    }
}

#pragma mark motion

- (void)drift:(CALayer *)layer dx:(CGFloat)dx dy:(CGFloat)dy duration:(CFTimeInterval)d {
    CGPoint p = layer.position;
    CABasicAnimation *an = [CABasicAnimation animationWithKeyPath:@"position"];
    an.fromValue = [NSValue valueWithCGPoint:p];
    an.toValue = [NSValue valueWithCGPoint:CGPointMake(p.x + dx, p.y + dy)];
    an.duration = d;
    an.autoreverses = YES;
    an.repeatCount = HUGE_VALF;
    an.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:an forKey:@"drift"];
}

- (void)startAmbient {
    [self drift:_glowA dx:70 dy:50 duration:6.5];
    [self drift:_glowB dx:-60 dy:-40 duration:8.0];
}

- (void)stopAmbient {
    [_glowA removeAnimationForKey:@"drift"];
    [_glowB removeAnimationForKey:@"drift"];
}

- (void)playIntro:(NSInteger)p {
    NSArray<UIView *> *rows = _rows[p];
    for (NSUInteger k = 0; k < rows.count; k++) {
        UIView *v = rows[k];
        v.alpha = 0;
        v.transform = CGAffineTransformMakeTranslation(0, 18);
        [UIView animateWithDuration:0.6 delay:0.045 * k usingSpringWithDamping:0.78 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{
            v.alpha = 1;
            v.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

- (void)selectPage:(NSInteger)i animated:(BOOL)animated {
    NSArray<NSString *> *titles = @[@"Основное", @"Хитбокс", @"Стиль"];
    NSInteger old = _page;
    _page = i;
    UIButton *tb = _tabs[i];
    void (^move)(void) = ^{ self->_pill.frame = tb.frame; };
    if (animated) {
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.7
                            options:UIViewAnimationOptionBeginFromCurrentState animations:move completion:nil];
    } else {
        move();
    }
    for (UIButton *b in _tabs) {
        UIColor *tc = (b.tag == i) ? [UIColor whiteColor] : White(0.5);
        if (animated) {
            [UIView transitionWithView:b duration:0.2
                               options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                            animations:^{ [b setTitleColor:tc forState:UIControlStateNormal]; } completion:nil];
        } else {
            [b setTitleColor:tc forState:UIControlStateNormal];
        }
    }
    if (animated) {
        [UIView transitionWithView:_pageTitle duration:0.22 options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ self->_pageTitle.text = titles[i]; } completion:nil];
    } else {
        _pageTitle.text = titles[i];
    }
    for (NSInteger k = 0; k < (NSInteger)_pages.count; k++) {
        UIScrollView *sv = _pages[k];
        if (k == i) {
            sv.hidden = NO;
            sv.alpha = 1;
            sv.transform = CGAffineTransformIdentity;
        } else if (animated && k == old) {
            CGFloat dir = (i > old) ? -1 : 1;
            [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
                sv.alpha = 0;
                sv.transform = CGAffineTransformMakeTranslation(dir * 18, 0);
            } completion:^(BOOL finished) {
                if (self->_page != k) sv.hidden = YES;
                sv.alpha = 1;
                sv.transform = CGAffineTransformIdentity;
            }];
        } else {
            sv.hidden = YES;
        }
    }
    if (animated && old != i) [self playIntro:i];
}

#pragma mark actions

- (void)tabTapped:(UIButton *)b {
    if (b.tag == _page) return;
    MMHaptic();
    [self selectPage:b.tag animated:YES];
}

- (void)toggleChanged:(MMToggle *)t {
    MMConfig *c = MMGetConfig();
    BOOL on = t.on;
    switch (t.tag) {
        case 1: c->autoSprint = on; [Defs() setBool:on forKey:@"mm.sprint"]; break;
        case 2: c->hitboxOn = on;   [Defs() setBool:on forKey:@"mm.hitbox"]; break;
        case 3:
            _rainbow = on;
            [Defs() setBool:on forKey:@"mm.rainbow"];
            [self updateTimers];
            [self updateRing:YES];
            break;
        case 4: c->noHurtCam = on;  [Defs() setBool:on forKey:@"mm.nohurt"]; break;
        default: break;
    }
    MMHaptic();
}

- (void)sliderChanged:(MMSlider *)s {
    MMConfig *c = MMGetConfig();
    float v = s.value;
    _valueLabels[@(s.tag)].text = [NSString stringWithFormat:@"%.2f", v];
    switch (s.tag) {
        case 10: c->up = v;    [Defs() setFloat:v forKey:@"mm.up"];    break;
        case 11: c->down = v;  [Defs() setFloat:v forKey:@"mm.down"];  break;
        case 12: c->left = v;  [Defs() setFloat:v forKey:@"mm.left"];  break;
        case 13: c->right = v; [Defs() setFloat:v forKey:@"mm.right"]; break;
        case 14: c->front = v; [Defs() setFloat:v forKey:@"mm.front"]; break;
        case 15: c->back = v;  [Defs() setFloat:v forKey:@"mm.back"];  break;
        case 20: case 21: case 22: {
            [Defs() setFloat:_sr.value forKey:@"mm.r"];
            [Defs() setFloat:_sg.value forKey:@"mm.g"];
            [Defs() setFloat:_sb.value forKey:@"mm.b"];
            [self applyAccent:[UIColor colorWithRed:_sr.value green:_sg.value blue:_sb.value alpha:1] animated:NO];
            [self updateRing:YES];
            break;
        }
        default: break;
    }
}

- (void)swatchTapped:(UIButton *)b {
    UIColor *col = b.backgroundColor;
    if (_rainbow) {
        _rainbow = NO;
        [Defs() setBool:NO forKey:@"mm.rainbow"];
        for (MMToggle *t in _toggles) { if (t.tag == 3) [t setOn:NO animated:YES]; }
        [self updateTimers];
    }
    CGFloat r = 0, g = 0, bl = 0, a = 0;
    [col getRed:&r green:&g blue:&bl alpha:&a];
    [Defs() setFloat:(float)r forKey:@"mm.r"];
    [Defs() setFloat:(float)g forKey:@"mm.g"];
    [Defs() setFloat:(float)bl forKey:@"mm.b"];
    [self setSlidersFromColor:col];
    [self applyAccent:col animated:YES];
    [self updateRing:YES];
    [self pulseAt:b];
    MMHaptic();
}

- (void)pan:(UIPanGestureRecognizer *)g {
    UIView *sv = self.superview;
    if (!sv) return;
    CGPoint t = [g translationInView:sv];
    CGPoint c = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    CGSize bs = sv.bounds.size;
    c.x = MAX(_size.width / 2 - 120, MIN(bs.width - _size.width / 2 + 120, c.x));
    c.y = MAX(_size.height / 2 - 90, MIN(bs.height - _size.height / 2 + 90, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:sv];
}

- (void)open {
    _token++;
    self.hidden = NO;
    self.alpha = 0;
    self.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.9, 0.9), CGAffineTransformMakeTranslation(0, 14));
    _closeBtn.transform = CGAffineTransformIdentity;
    [self.superview bringSubviewToFront:self];
    [self refreshStatus];
    [self updateTimers];
    [self startAmbient];
    [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.alpha = 1;
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
    [self playIntro:_page];
}

- (void)close {
    NSInteger tok = ++_token;
    [UIView animateWithDuration:0.24 delay:0
                        options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.alpha = 0;
        self.transform = CGAffineTransformMakeScale(0.92, 0.92);
        self->_closeBtn.transform = CGAffineTransformMakeRotation((CGFloat)M_PI_2);
    } completion:^(BOOL finished) {
        if (tok != self->_token) return;
        self.hidden = YES;
        self.transform = CGAffineTransformIdentity;
        self->_closeBtn.transform = CGAffineTransformIdentity;
        [self stopAmbient];
        [self updateTimers];
    }];
}

@end

#pragma mark - installer

@implementation ModMenu

static MMPanel *sPanel;

+ (UIWindow *)gameWindow {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *w = app.keyWindow;
    if (!w) {
        for (UIWindow *x in app.windows) { if (!x.hidden) { w = x; break; } }
    }
    return w;
}

+ (void)installWhenReady {
    [self tryInstall:0];
}

+ (void)tryInstall:(int)attempt {
    UIWindow *w = [self gameWindow];
    if (!w) {
        if (attempt > 240) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self tryInstall:attempt + 1];
        });
        return;
    }
    LoadConfig();
    MMInstallGameHooks();

    // hidden entry: 3 fingers, 3 taps (the game keeps getting the touches)
    UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onTripleTap:)];
    g.numberOfTapsRequired = 3;
    g.numberOfTouchesRequired = 3;
    g.cancelsTouchesInView = NO;
    g.delaysTouchesBegan = NO;
    g.delaysTouchesEnded = NO;
    [w addGestureRecognizer:g];
}

+ (void)onTripleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    UIWindow *w = [self gameWindow];
    if (!w) return;
    if (!sPanel) {
        CGSize s = w.bounds.size;
        CGFloat pw = MIN(540, s.width - 40), ph = MIN(320, s.height - 28);
        sPanel = [[MMPanel alloc] initWithFrame:CGRectMake((s.width - pw) / 2, (s.height - ph) / 2, pw, ph)];
        sPanel.hidden = YES;
    }
    if (sPanel.superview != w) [w addSubview:sPanel];
    [sPanel open];
}

@end
