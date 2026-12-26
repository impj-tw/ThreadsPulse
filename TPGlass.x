#import "TPGlass.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "TPGlassMesh.h"
#import "TPLog.h"
#import "TPPrefs.h"

static BOOL TPSystemAtLeast(NSInteger major) {
    return [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){ major, 0, 0 }];
}

BOOL TPGlassSupported(void) { return !TPSystemAtLeast(26); }

#pragma mark - What is behind the glass

// Private Core Animation pieces, the same ones UIVisualEffectView is built on. The system
// composites them, so a scrolling feed costs Threads nothing per frame. If anything is missing,
// the glass falls back to a plain UIVisualEffectView.
@interface NSObject (TPGlassPrivate)
+ (id)filterWithType:(NSString *)type;
+ (id)meshTransformWithVertexCount:(NSUInteger)vertexCount
                          vertices:(TPGlassVertex *)vertices
                         faceCount:(NSUInteger)faceCount
                             faces:(TPGlassFace *)faces
                depthNormalization:(NSString *)depthNormalization;
- (void)setSubdivisionSteps:(int)steps;
@end

// Colors, rim and spacing of the tabs are measured on Threads' own glass tab bar in dark mode.
static const CGFloat kTPGlassBlur = 8, kTPGlassSaturation = 1.6;

static Class TPMeshClass(void) { return NSClassFromString(@"CAMutableMeshTransform"); }

// Bending the edge needs iOS 17: the older systems get the frosted version.
static BOOL TPGlassCanBend(void) {
    static BOOL can;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        can = TPSystemAtLeast(17) && NSClassFromString(@"CABackdropLayer") &&
              [NSClassFromString(@"CAFilter") respondsToSelector:@selector(filterWithType:)] &&
              [TPMeshClass() respondsToSelector:@selector(meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:)];
    });
    return can;
}

@interface TPBackdropView : UIView
@end

@implementation TPBackdropView {
    CGSize _meshSize;
    CGFloat _meshRadius;
}

+ (Class)layerClass { return NSClassFromString(@"CABackdropLayer") ?: CALayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        Class filter = NSClassFromString(@"CAFilter");
        id saturate = [filter filterWithType:@"colorSaturate"], blur = [filter filterWithType:@"gaussianBlur"];
        [saturate setValue:@(kTPGlassSaturation) forKey:@"inputAmount"];
        [blur setValue:@(kTPGlassBlur) forKey:@"inputRadius"];
        [blur setValue:@YES forKey:@"inputNormalizeEdges"];
        if (saturate && blur) self.layer.filters = @[saturate, blur];
        [self.layer setValue:@1 forKey:@"scale"];   // full resolution: the area is small
        self.layer.rasterizationScale = UIScreen.mainScreen.scale;
    }
    return self;
}

- (void)bendForRadius:(CGFloat)radius {
    CGSize size = self.bounds.size;
    if (CGSizeEqualToSize(size, _meshSize) && radius == _meshRadius) return;
    _meshSize = size;
    _meshRadius = radius;
    TPGlassVertex *vertices = calloc(kTPGlassMaxVertices, sizeof(TPGlassVertex));
    TPGlassFace *faces = calloc(kTPGlassMaxFaces, sizeof(TPGlassFace));
    CGFloat band = MIN(15, radius * 0.6);
    int count = vertices && faces ? TPGlassBuildMesh(size.width, size.height, radius, band, band * 1.2, vertices, faces) : 0;
    id mesh = count ? [TPMeshClass() meshTransformWithVertexCount:kTPGlassMaxVertices vertices:vertices
                                                        faceCount:count faces:faces depthNormalization:@"none"] : nil;
    if ([mesh respondsToSelector:@selector(setSubdivisionSteps:)]) [mesh setSubdivisionSteps:0];
    [self.layer setValue:mesh forKey:@"meshTransform"];
    free(vertices);
    free(faces);
}
@end

#pragma mark - Glass

static const CGFloat kTPGlassMargin = 28;   // room for the shadow around the glass

@interface TPGlassView : UIView
@property (nonatomic) CGFloat cornerRadius;
- (void)showPill:(CGRect)frame animated:(BOOL)animated;   // behind the selected tab; CGRectNull hides it
@end

@implementation TPGlassView {
    UIView *_clip, *_tint, *_pill;
    TPBackdropView *_bent;          // iOS 17 and newer
    UIVisualEffectView *_frosted;   // older, or when the private pieces are missing
    UIImageView *_edge;             // bright rim and outer shadow, drawn once per size and theme
    NSString *_edgeKey;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        _clip = [UIView new];
        _clip.clipsToBounds = YES;
        // While a parent fades, a group would cut the glass off from what is behind it.
        self.layer.allowsGroupOpacity = _clip.layer.allowsGroupOpacity = NO;
        [self addSubview:_clip];
        if (TPGlassCanBend()) {
            _bent = [TPBackdropView new];
            [_clip addSubview:_bent];
        } else {
            _frosted = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
            [_clip addSubview:_frosted];
        }
        _tint = [UIView new];
        [_clip addSubview:_tint];
        _pill = [UIView new];
        _pill.alpha = 0;
        _pill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
            return [UIColor colorWithWhite:0 alpha:t.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.45 : 0.07];
        }];
        [_clip addSubview:_pill];
        _edge = [UIImageView new];
        [self addSubview:_edge];
        [self updateTint];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(updateTint)
                                                   name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    }
    return self;
}

- (void)updateTint {
    BOOL solid = UIAccessibilityIsReduceTransparencyEnabled(), frosted = _frosted != nil;
    _bent.hidden = _frosted.hidden = solid;
    _tint.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        BOOL dark = t.userInterfaceStyle == UIUserInterfaceStyleDark;
        // The system's frosted material brings its own tint, so it needs less.
        CGFloat alpha = solid ? 1 : frosted ? 0.18 : dark ? 0.68 : 0.55;
        return [UIColor colorWithWhite:dark ? 0.19 : 1 alpha:alpha];
    }];
}

- (void)setCornerRadius:(CGFloat)radius {
    if (radius == _cornerRadius) return;
    _cornerRadius = radius;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    if (CGRectIsEmpty(b)) return;
    CGFloat radius = MIN(_cornerRadius, MIN(b.size.width, b.size.height) / 2);
    _clip.frame = b;
    _clip.layer.cornerRadius = radius;
    _bent.frame = _frosted.frame = _tint.frame = b;
    [_bent bendForRadius:radius];
    _edge.frame = CGRectInset(b, -kTPGlassMargin, -kTPGlassMargin);
    [self drawEdgeWithRadius:radius];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) [self setNeedsLayout];
}

- (void)drawEdgeWithRadius:(CGFloat)radius {
    CGSize size = self.bounds.size;
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    NSString *key = [NSString stringWithFormat:@"%.1f %.1f %.1f %d", size.width, size.height, radius, dark];
    if ([key isEqualToString:_edgeKey]) return;
    _edgeKey = key;
    CGRect canvas = CGRectMake(0, 0, size.width + 2 * kTPGlassMargin, size.height + 2 * kTPGlassMargin);
    CGRect glass = CGRectInset(canvas, kTPGlassMargin, kTPGlassMargin);
    UIBezierPath *shape = [UIBezierPath bezierPathWithRoundedRect:glass cornerRadius:radius];
    UIBezierPath *around = [UIBezierPath bezierPathWithRect:canvas];
    [around appendPath:shape];
    around.usesEvenOddFillRule = YES;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    _edge.image = [[[UIGraphicsImageRenderer alloc] initWithSize:canvas.size format:format] imageWithActions:^(UIGraphicsImageRendererContext *r) {
        CGContextRef c = r.CGContext;
        // Shadow outside only: under see-through glass it would look like dirt.
        CGContextSaveGState(c);
        [around addClip];
        CGContextSetShadowWithColor(c, CGSizeMake(0, 5), 18, [UIColor colorWithWhite:0 alpha:dark ? 0.1 : 0.16].CGColor);
        [UIColor.blackColor setFill];
        // A little smaller than the glass, so only its shadow reaches the edge.
        [[UIBezierPath bezierPathWithRoundedRect:CGRectInset(glass, 1, 1) cornerRadius:radius - 1] fill];
        CGContextRestoreGState(c);

        // Rim: along the top and the bottom, fading out towards the sides.
        CGContextSaveGState(c);
        [shape addClip];
        CGContextSetLineWidth(c, 2);
        CGContextAddPath(c, shape.CGPath);
        CGContextReplacePathWithStrokedPath(c);
        CGContextClip(c);
        CGFloat strong = dark ? 0.26 : 0.95, weak = dark ? 0 : 0.30;
        NSArray *colors = @[(id)[UIColor colorWithWhite:1 alpha:strong].CGColor, (id)[UIColor colorWithWhite:1 alpha:weak].CGColor,
                            (id)[UIColor colorWithWhite:1 alpha:weak].CGColor, (id)[UIColor colorWithWhite:1 alpha:strong].CGColor];
        CGFloat stops[] = { 0, 0.3, 0.7, 1 };
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, stops);
        CGContextDrawLinearGradient(c, gradient, glass.origin, CGPointMake(CGRectGetMinX(glass), CGRectGetMaxY(glass)),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
        CGContextRestoreGState(c);

        // Hairline outside it, so white glass on a white page still has an edge.
        CGContextSaveGState(c);
        [around addClip];
        [[UIColor colorWithWhite:0 alpha:dark ? 0.35 : 0.10] setStroke];
        shape.lineWidth = 1;
        [shape stroke];
        CGContextRestoreGState(c);
    }];
}

- (void)showPill:(CGRect)frame animated:(BOOL)animated {
    if (CGRectIsNull(frame)) { _pill.alpha = 0; return; }
    if (_pill.alpha == 1 && CGRectEqualToRect(_pill.frame, frame)) return;
    BOOL wasShown = _pill.alpha > 0;
    void (^place)(void) = ^{
        self->_pill.frame = frame;
        self->_pill.layer.cornerRadius = frame.size.height / 2;
    };
    if (!animated || !wasShown || !self.window) {
        [UIView performWithoutAnimation:place];
        _pill.alpha = 1;
        return;
    }
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:place completion:nil];
}
@end

#pragma mark - Threads' views

@interface IGTabBar : UIView
- (NSArray<UIButton *> *)buttons;
- (NSInteger)direction;
@end

@interface IGTabBarButton : UIButton
@end

@interface _TtC17BCNFloatingButton17BCNFloatingButton : UIButton
@end

// What was changed on one of Threads' views, to put it back when the switch goes off.
@interface TPGlassState : NSObject
@property (nonatomic, strong) TPGlassView *glass;
@property (nonatomic) BOOL on;
@property (nonatomic, strong) UIColor *color;           // the bar's or button's own colour
@property (nonatomic) CGFloat borderWidth;
@property (nonatomic, strong) UIImage *image;           // the tab's own grey icon
@property (nonatomic, copy) UIButtonConfigurationUpdateHandler paint;   // colours the floating button's own icon
@property (nonatomic) CGFloat parked;                   // floating button: 1 while it waits behind the bar, 0 when it is out
@property (nonatomic) CGFloat alpha;                    // floating button: the alpha Threads set, while parked
@end
@implementation TPGlassState
@end

static BOOL gGlassOn, gPinned;      // the two switches: Liquid Glass Tab Bar, Keep Tab Bar Visible
static __weak IGTabBar *gBar;
static NSHashTable *gFloating;      // the floating buttons seen so far, held weakly

static const void *kTPGlassStateKey = &kTPGlassStateKey;
static TPGlassState *TPGlassStateOf(id view) { return objc_getAssociatedObject(view, kTPGlassStateKey); }
static TPGlassState *TPGlassMakeState(id view) {
    TPGlassState *s = TPGlassStateOf(view);
    if (!s) objc_setAssociatedObject(view, kTPGlassStateKey, s = [TPGlassState new], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return s;
}

static BOOL TPGlassBoolIvar(id object, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(object), name);
    return iv && *((uint8_t *)(__bridge void *)object + ivar_getOffset(iv)) == 1;
}
static UIView *TPGlassViewIvar(id object, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(object), name);
    UIView *v = iv ? object_getIvar(object, iv) : nil;
    return [v isKindOfClass:UIView.class] ? v : nil;
}

static UIView *TPSubviewNamed(UIView *view, NSString *part) {
    for (UIView *s in view.subviews) if ([NSStringFromClass(s.class) containsString:part]) return s;
    return nil;
}

// The switch sits inside Threads, so glass that crashes it at launch could never be turned off.
// Each launch counts itself when the first glass appears and takes that back once it has run for
// a few seconds or left the screen. After two in a row that didn't get that far, the switch goes off.
static NSString *const kTPGlassStarts = @"tp_glass_starts";

static void TPGlassStartedWell(void) { [[TPPrefs defaults] removeObjectForKey:kTPGlassStarts]; }

static void TPGlassCountStart(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSUserDefaults *d = [TPPrefs defaults];
        [d setInteger:[d integerForKey:kTPGlassStarts] + 1 forKey:kTPGlassStarts];
        [d synchronize];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ TPGlassStartedWell(); });
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil
                                                    usingBlock:^(NSNotification *n) { TPGlassStartedWell(); }];
    });
}

static TPGlassView *TPGlassNewView(void) {
    TPGlassCountStart();
    return [TPGlassView new];
}

#pragma mark Tab bar

// Threads' own special looks (its Threads 95 style, the throwback home) stay as they are.
static BOOL TPGlassFitsBar(IGTabBar *bar) {
    return gGlassOn && [bar respondsToSelector:@selector(buttons)] && [bar respondsToSelector:@selector(direction)] &&
           bar.direction == 0 && bar.bounds.size.width > bar.bounds.size.height &&
           !TPGlassBoolIvar(bar, "_throwbackHomeBackgroundActive") && !TPSubviewNamed(bar, @"Threads95");
}

// Threads paints the icons of the other tabs grey, too faint on glass: they take the text colour.
static void TPGlassTabIcon(UIButton *button, BOOL on) {
    TPGlassState *s = TPGlassStateOf(button);
    UIImage *now = [button imageForState:UIControlStateNormal];
    if (on) {
        if (!s) s = TPGlassMakeState(button);
        if (!s.on) {
            s.color = button.tintColor;
            button.tintColor = UIColor.labelColor;
            s.on = YES;   // from here on, tints set by Threads are kept for later (see the hooks)
        }
        if (now && now.renderingMode != UIImageRenderingModeAlwaysTemplate) {
            s.image = now;
            [button setImage:[now imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
        }
    } else if (s.on) {
        s.on = NO;
        if (s.image && now.renderingMode == UIImageRenderingModeAlwaysTemplate) [button setImage:s.image forState:UIControlStateNormal];
        button.tintColor = s.color;
        s.image = nil;
    }
}

// The grey square behind the middle +. When Threads lets that + float on its own after the bar
// hides, the square is all it has, so it stays.
static void TPGlassPlusSquare(UIButton *button, BOOL hide) {
    UIView *pill = TPSubviewNamed(button, @"BCNElevationView");
    if (!pill) return;
    for (id target in button.allTargets)
        if (TPGlassBoolIvar(target, "floatingPlusCreateButtonEnabled")) hide = NO;
    pill.alpha = hide ? 0 : 1;
}

static void TPGlassPlacePill(IGTabBar *bar, BOOL animated) {
    TPGlassState *s = TPGlassStateOf(bar);
    if (!s.on) return;
    CGRect area = CGRectNull;
    for (UIButton *b in bar.buttons) {
        if (!b.selected) continue;
        CGFloat h = s.glass.bounds.size.height - 8, w = MAX(b.bounds.size.width + 20, h);   // wider than the tab itself
        CGPoint c = [bar convertPoint:b.center toView:s.glass];
        area = CGRectMake(c.x - w / 2, (s.glass.bounds.size.height - h) / 2, w, h);
        break;
    }
    [s.glass showPill:area animated:animated];
}

// Runs after Threads has laid the bar out. The bar keeps its size, so the pages' own insets and
// hiding while scrolling work as before; only what is drawn in it changes.
static void TPGlassLayoutBar(IGTabBar *bar) {
    TPGlassState *s = TPGlassStateOf(bar);
    BOOL on = TPGlassFitsBar(bar);
    if (!on && !s.on) return;
    NSArray<UIButton *> *buttons = bar.buttons;
    UIView *divider = TPGlassViewIvar(bar, "_dividerLine");
    if (on != s.on) {
        if (on) {
            s = TPGlassMakeState(bar);
            s.color = bar.backgroundColor;
            bar.backgroundColor = UIColor.clearColor;
            s.on = YES;   // from here on, colours set by Threads are kept for later (see the hooks)
            s.glass = TPGlassNewView();
            [bar insertSubview:s.glass atIndex:0];
        } else {
            s.on = NO;
            bar.backgroundColor = s.color;
            [s.glass removeFromSuperview];
            s.glass = nil;
        }
        divider.hidden = on;
        TPLogWrite(@"glass", [NSString stringWithFormat:@"tab bar %@ (%@), %@, bottom %.0f", on ? @"on" : @"off",
                              TPGlassCanBend() ? @"bent" : @"frosted", NSStringFromCGRect(bar.bounds), bar.safeAreaInsets.bottom]);
    }
    for (UIButton *b in buttons) { TPGlassTabIcon(b, on); TPGlassPlusSquare(b, on); }
    if (!on) return;

    CGSize size = bar.bounds.size;
    BOOL home = size.height > 60;   // 49 pt plus the home indicator's area, where there is one
    CGFloat gap = home ? 21 : 4, side = home ? 21 : 12;
    CGFloat height = MIN(62, size.height - gap), width = MIN(size.width - 2 * side, 460);
    CGRect glass = CGRectMake((size.width - width) / 2, size.height - gap - height, width, height);
    s.glass.frame = glass;
    s.glass.cornerRadius = height / 2;

    CGFloat left = CGFLOAT_MAX, right = -CGFLOAT_MAX;
    for (UIButton *b in buttons) {
        left = MIN(left, b.center.x - b.bounds.size.width / 2);
        right = MAX(right, b.center.x + b.bounds.size.width / 2);
    }
    if (right - left > 1) {
        CGRect inner = CGRectInset(glass, 14, 0);
        CGFloat scale = inner.size.width / (right - left);
        // Threads has just set these again, so the numbers always start from its own layout.
        for (UIButton *b in buttons) {
            CGRect bounds = b.bounds;
            bounds.size.width *= scale;
            b.center = CGPointMake(inner.origin.x + (b.center.x - left) * scale, CGRectGetMidY(glass));
            b.bounds = bounds;
        }
    }
    TPGlassPlacePill(bar, NO);
}

#pragma mark Floating button

// Only buttons filled with the page's own light or dark grey. A coloured, inverted or see-through
// one has an icon made for that fill, which could disappear on glass.
static BOOL TPGlassPlainFill(UIColor *color, UITraitCollection *traits) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![[color resolvedColorWithTraitCollection:traits] getRed:&r green:&g blue:&b alpha:&a] || a < 0.1) return NO;
    CGFloat high = MAX(r, MAX(g, b)), low = MIN(r, MIN(g, b));
    return high - low < 0.15 && (traits.userInterfaceStyle == UIUserInterfaceStyleDark ? high < 0.5 : low > 0.6);
}

// Threads colours the icon in the button's update handler, grey on the feed: too faint on glass, so
// it takes the text colour like the tabs. Its own handler still runs and is put back afterwards.
static void TPGlassFloatingIcon(UIButton *button, BOOL on) {
    TPGlassState *s = TPGlassStateOf(button);
    if (on) {
        UIButtonConfigurationUpdateHandler own = s.paint = button.configurationUpdateHandler;
        if (!own) return;
        button.configurationUpdateHandler = ^(UIButton *b) {
            own(b);
            UIButtonConfiguration *c = b.configuration;
            c.baseForegroundColor = b.highlighted ? [UIColor.labelColor colorWithAlphaComponent:0.7] : UIColor.labelColor;
            b.configuration = c;
        };
    } else if (s.paint) {
        button.configurationUpdateHandler = s.paint;
        s.paint = nil;
    }
    [button setNeedsUpdateConfiguration];
}

static void TPGlassLayoutFloating(UIButton *button) {
    TPGlassState *s = TPGlassStateOf(button);
    UIView *base = TPGlassViewIvar(button, "backgroundView");
    BOOL on = gGlassOn && base && !TPGlassBoolIvar(button, "isThreads95Style") &&
              TPGlassPlainFill(s.on ? s.color : base.backgroundColor, button.traitCollection);
    if (!on && !s.on) return;
    if (on != s.on) {
        if (on) {
            s = TPGlassMakeState(button);
            s.color = base.backgroundColor;
            s.borderWidth = base.layer.borderWidth;
            s.glass = TPGlassNewView();
            [base insertSubview:s.glass atIndex:0];
        } else {
            [s.glass removeFromSuperview];
            s.glass = nil;
        }
        s.on = on;
        base.backgroundColor = on ? UIColor.clearColor : s.color;
        base.layer.borderWidth = on ? 0 : s.borderWidth;
        button.layer.allowsGroupOpacity = base.layer.allowsGroupOpacity = !on;
        TPGlassFloatingIcon(button, on);
        TPLogWrite(@"glass", [NSString stringWithFormat:@"floating button %@, %@, radius %.0f", on ? @"on" : @"off",
                              NSStringFromCGRect(button.bounds), base.layer.cornerRadius]);
    }
    if (!on) return;
    s.glass.frame = base.bounds;
    s.glass.cornerRadius = base.layer.cornerRadius;
    // The glass brings its own shadow. Threads sets this path on every layout, so it comes back by itself.
    CGPathRef none = CGPathCreateWithRect(CGRectMake(CGRectGetMidX(button.bounds), CGRectGetMidY(button.bounds), 0.01, 0.01), NULL);
    button.layer.shadowPath = none;
    CGPathRelease(none);
}

// On the feed Threads keeps the floating + right behind the bar and lets the bar uncover it when it
// slides away. The solid bar hid it, the capsule is narrower: its corner stuck out at the right end.
// Behind a pinned bar the button would grow and rise as if the bar had gone, so it is hidden there too.
// 1 = the bar is in front of the button, 0 = it has moved off it, or the button is somewhere else.
static CGFloat TPGlassParked(UIView *button) {
    IGTabBar *bar = gBar;
    UIView *page = bar.superview;
    if (!bar.window || bar.hidden || !(gPinned || TPGlassStateOf(bar).on) || ![button isDescendantOfView:page]) return 0;
    // The bar's place is the bottom of the page, all across it, so only the heights matter.
    CGFloat bottom = page.bounds.size.height, half = bar.bounds.size.height / 2;
    CGFloat y = [button.superview convertPoint:button.center toView:page].y;
    if (half <= 0 || fabs(y - (bottom - half)) > half) return 0;
    return 1 - MIN(MAX((CGRectGetMaxY(bar.frame) - bottom) / half, 0), 1);
}

static void TPGlassPark(UIView *button) {
    if (!button.window) return;   // checked again when its page comes back
    CGFloat parked = TPGlassParked(button), alpha = button.alpha;   // Threads' own alpha (see the hooks)
    TPGlassState *s = TPGlassStateOf(button);
    if (parked == s.parked) return;
    if (!s) s = TPGlassMakeState(button);
    s.parked = parked;
    button.alpha = alpha;
    if (parked == 0 || parked == 1) TPLogWrite(@"glass", parked ? @"floating button hidden behind the bar" : @"floating button out");
}

static void TPGlassParkAll(void) {
    for (UIView *button in gFloating.allObjects) TPGlassPark(button);
}

#pragma mark - Hooks

%group Glass

// All pages move the bar through this while they scroll. It is told that nothing moved, so it also
// keeps the right state for when the switch goes off. iOS 26's bar works differently (see Tweak.x).
%hook _TtC21BCNRootViewController21BCNRootViewController
- (void)moveDownTabBarToOffset:(CGFloat)offset percentTransitioned:(CGFloat)percent {
    if (!gPinned) { %orig; return; }
    %orig(0, 0);
    // A bar that was away when the switch went on can be left below the page until the page is laid out again.
    IGTabBar *bar = gBar;
    if (CGRectGetMaxY(bar.frame) > bar.superview.bounds.size.height + 1) [bar.superview setNeedsLayout];
}
%end

%hook IGTabBar
- (void)layoutSubviews {
    %orig;
    gBar = self;
    TPGlassLayoutBar(self);
    TPGlassParkAll();
}
// Threads slides the bar away with this while the feed scrolls, and hides it on some pages.
- (void)setTransform:(CGAffineTransform)transform {
    %orig;
    TPGlassParkAll();
}
// Laying the page out again can also put the bar back in its place.
- (void)setFrame:(CGRect)frame {
    %orig;
    TPGlassParkAll();
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    TPGlassParkAll();
}
// While the glass is shown the bar itself stays clear, and Threads gets the colour it set.
- (void)setBackgroundColor:(UIColor *)color {
    TPGlassState *s = TPGlassStateOf(self);
    if (s.on) s.color = color;
    else %orig;
}
- (UIColor *)backgroundColor {
    TPGlassState *s = TPGlassStateOf(self);
    return s.on ? s.color : %orig;
}
// The posts beside and below the capsule can be seen, so they can be tapped. The 8 pt right next to
// it still belong to the bar: just missing a tab shouldn't open a post.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    BOOL inside = %orig;
    TPGlassState *s = TPGlassStateOf(self);
    if (!inside || !s.on || CGRectContainsPoint(CGRectInset(s.glass.frame, -8, -8), point)) return inside;
    // The + that stays on screen when the bar hides is outside the capsule.
    for (UIView *v in self.subviews)
        if (v != s.glass && !v.hidden && CGRectContainsPoint(v.frame, point)) return YES;
    return NO;
}
%end

%hook IGTabBarButton
- (void)setSelected:(BOOL)selected {
    %orig;
    UIView *bar = self.superview;
    if (selected && [bar isKindOfClass:%c(IGTabBar)]) TPGlassPlacePill((IGTabBar *)bar, YES);
}
- (void)setTintColor:(UIColor *)color {
    TPGlassState *s = TPGlassStateOf(self);
    if (s.on) s.color = color;
    else %orig;
}
%end

%hook _TtC17BCNFloatingButton17BCNFloatingButton
- (void)layoutSubviews {
    %orig;
    [gFloating addObject:self];
    TPGlassLayoutFloating(self);
    TPGlassPark(self);
}
// The pages of the other tabs are taken off screen, so they miss it when the switch changes.
- (void)didMoveToWindow {
    %orig;
    if (self.window) [self setNeedsLayout];
}
// While the button is parked Threads gets the alpha it set, and only the shown one is lower.
- (void)setAlpha:(CGFloat)alpha {
    TPGlassState *s = TPGlassStateOf(self);
    s.alpha = alpha;
    %orig(alpha * (1 - s.parked));
}
- (CGFloat)alpha {
    TPGlassState *s = TPGlassStateOf(self);
    return s.parked > 0 ? s.alpha : %orig;
}
// Taps next to the capsule go to the posts, not to a button nobody can see.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return TPGlassStateOf(self).parked == 1 ? nil : %orig;
}
%end

%end

static void TPGlassRelayout(UIView *view) {
    if ([view isKindOfClass:%c(IGTabBar)] || [view isKindOfClass:%c(_TtC17BCNFloatingButton17BCNFloatingButton)]) [view setNeedsLayout];
    for (UIView *s in view.subviews) TPGlassRelayout(s);
}

// Nothing in Threads is hooked until one of the two switches is on for the first time.
void TPGlassReload(void) {
    static BOOL hooked;
    if (!TPGlassSupported()) return;
    gGlassOn = [TPPrefs boolForKey:TPKeyGlass];
    gPinned = [TPPrefs boolForKey:TPKeyPinTabBar];
    if ((gGlassOn || gPinned) && !hooked) {
        hooked = YES;
        gFloating = [NSHashTable weakObjectsHashTable];
        %init(Glass);
    }
    for (UIWindow *w in UIApplication.sharedApplication.windows) TPGlassRelayout(w);
}

%ctor {
    @autoreleasepool {
        if (!TPGlassSupported()) return;
        if ([[TPPrefs defaults] integerForKey:kTPGlassStarts] >= 2) {
            [TPPrefs setBool:NO forKey:TPKeyGlass];
            TPGlassStartedWell();
            TPLogWrite(@"glass", @"switched off: Threads closed twice right after showing it");
        }
        TPGlassReload();
    }
}
