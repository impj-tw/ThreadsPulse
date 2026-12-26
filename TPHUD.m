#import "TPHUD.h"
#import "TPUI.h"

@implementation TPHUD

static NSMutableArray<UIView *> *sTPToasts;

// Stacks the toasts up from the bottom. A new one goes straight to its place; the others slide.
static void TPLayoutToasts(UIWindow *win, UIView *added) {
    CGFloat bottom = win.bounds.size.height - win.safeAreaInsets.bottom - 86;
    for (UIView *v in sTPToasts.reverseObjectEnumerator) {
        CGRect f = v.frame;
        f.origin.y = bottom - f.size.height;
        bottom = f.origin.y - 8;
        if (v == added) v.frame = f;
        else [UIView animateWithDuration:0.25 animations:^{ v.frame = f; }];
    }
}

+ (void)toast:(NSString *)text {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = TPKeyWindow();
        if (!win || !text.length) return;
        if (!sTPToasts) sTPToasts = [NSMutableArray array];
        while (sTPToasts.count >= 4) { [sTPToasts.firstObject removeFromSuperview]; [sTPToasts removeObjectAtIndex:0]; }

        UIVisualEffectView *pill = [[UIVisualEffectView alloc]
            initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
        pill.layer.cornerRadius = 20;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.clipsToBounds = YES;
        pill.layer.borderWidth = 0.5;
        pill.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.15].CGColor;

        UILabel *l = [UILabel new];
        l.text = text;
        l.textColor = UIColor.whiteColor;
        l.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;

        CGFloat maxW = win.bounds.size.width - 72;
        CGSize s = [l sizeThatFits:CGSizeMake(maxW, CGFLOAT_MAX)];
        CGFloat w = MIN(s.width, maxW) + 36, h = s.height + 24;
        l.frame = CGRectMake(18, 12, w - 36, s.height);
        [pill.contentView addSubview:l];
        pill.frame = CGRectMake((win.bounds.size.width - w) / 2, 0, w, h);
        [sTPToasts addObject:pill];
        [win addSubview:pill];
        TPLayoutToasts(win, pill);
        pill.alpha = 0;
        pill.transform = CGAffineTransformMakeTranslation(0, 14);

        NSTimeInterval stay = ([text hasPrefix:@"[TP]"] ? 4.0 : 2.0)
                            + MAX(0, (NSInteger)[text componentsSeparatedByString:@"\n"].count - 1) * 1.5;
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.5 options:0
                         animations:^{ pill.alpha = 1; pill.transform = CGAffineTransformIdentity; } completion:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.3 + stay) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.3 animations:^{ pill.alpha = 0; } completion:^(BOOL f2) {
                [pill removeFromSuperview];
                if ([sTPToasts containsObject:pill]) {
                    [sTPToasts removeObject:pill];
                    TPLayoutToasts(win, nil);
                }
            }];
        });
    });
}

static UIView *sTPBanner;

+ (void)dismissBanner:(UIView *)v {
    if (!v || v != sTPBanner) return;
    sTPBanner = nil;
    [UIView animateWithDuration:0.25 animations:^{
        v.alpha = 0;
        v.transform = CGAffineTransformMakeTranslation(0, -20);
    } completion:^(BOOL f) { [v removeFromSuperview]; }];
}

+ (void)bannerWithText:(NSString *)text symbol:(NSString *)symbol action:(NSString *)actionTitle
              position:(NSInteger)position handler:(void (^)(void))handler {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = TPKeyWindow();
        if (!win) return;
        if (sTPBanner) { [sTPBanner removeFromSuperview]; sTPBanner = nil; }

        CGFloat w = MIN(win.bounds.size.width - 32, 420), h = 52;
        UIVisualEffectView *bar = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
        CGFloat y;
        if (position == 1)      y = (win.bounds.size.height - h) / 2;
        else if (position == 2) y = win.bounds.size.height - win.safeAreaInsets.bottom - h - 84;
        else                    y = win.safeAreaInsets.top + 8;
        bar.frame = CGRectMake((win.bounds.size.width - w) / 2, y, w, h);
        bar.layer.cornerRadius = h / 2;
        bar.layer.cornerCurve = kCACornerCurveContinuous;
        bar.clipsToBounds = YES;
        bar.layer.borderWidth = 0.5;
        bar.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.15].CGColor;

        UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(16, (h - 22) / 2, 22, 22)];
        icon.image = [UIImage systemImageNamed:symbol ?: @"link"
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]];
        icon.contentMode = UIViewContentModeCenter;
        icon.tintColor = [UIColor colorWithWhite:1 alpha:0.85];
        [bar.contentView addSubview:icon];

        UILabel *action = [UILabel new];
        action.text = actionTitle;
        action.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        action.textColor = UIColor.whiteColor;
        action.textAlignment = NSTextAlignmentCenter;
        action.backgroundColor = [TPUI accent];
        action.layer.cornerRadius = 15;
        action.clipsToBounds = YES;
        CGFloat aw = MAX(64, [action sizeThatFits:CGSizeMake(200, 30)].width + 24);
        action.frame = CGRectMake(w - aw - 11, (h - 30) / 2, aw, 30);
        [bar.contentView addSubview:action];

        UILabel *label = [UILabel new];
        label.text = text;
        label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        label.textColor = UIColor.whiteColor;
        label.frame = CGRectMake(46, 0, CGRectGetMinX(action.frame) - 54, h);
        [bar.contentView addSubview:label];

        __weak UIView *weakBar = bar;
        void (^tap)(void) = [handler copy];
        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = bar.bounds;
        [hit addAction:[UIAction actionWithHandler:^(UIAction *a) {
            [TPHUD dismissBanner:weakBar];
            if (tap) tap();
        }] forControlEvents:UIControlEventTouchUpInside];
        [bar.contentView addSubview:hit];

        UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(tp_bannerSwiped:)];
        swipe.direction = (position == 2) ? UISwipeGestureRecognizerDirectionDown
                                          : (UISwipeGestureRecognizerDirectionUp | UISwipeGestureRecognizerDirectionDown);
        [bar addGestureRecognizer:swipe];

        sTPBanner = bar;
        [win addSubview:bar];
        bar.alpha = 0;
        bar.transform = position == 1 ? CGAffineTransformMakeScale(0.9, 0.9)
                                      : CGAffineTransformMakeTranslation(0, position == 2 ? 24 : -24);
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.5 options:0
                         animations:^{ bar.alpha = 1; bar.transform = CGAffineTransformIdentity; } completion:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [TPHUD dismissBanner:weakBar];
        });
    });
}

+ (void)tp_bannerSwiped:(UISwipeGestureRecognizer *)g {
    [TPHUD dismissBanner:g.view];
}
@end
