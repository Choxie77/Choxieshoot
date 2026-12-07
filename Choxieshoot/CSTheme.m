#import "CSTheme.h"

CGFloat const CSSpace4 = 4.0;
CGFloat const CSSpace8 = 8.0;
CGFloat const CSSpace12 = 12.0;
CGFloat const CSSpace16 = 16.0;
CGFloat const CSSpace24 = 24.0;

CGFloat const CSRadiusSmall = 6.0;
CGFloat const CSRadiusMedium = 10.0;
CGFloat const CSRadiusLarge = 14.0;
CGFloat const CSRadiusXL = 18.0;

@implementation CSTheme

+ (NSColor *)dynamicColorWithName:(NSString *)name dark:(NSColor *)dark light:(NSColor *)light {
    return [NSColor colorWithName:name dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSAppearanceName best = [appearance bestMatchFromAppearancesWithNames:@[
            NSAppearanceNameAqua, NSAppearanceNameDarkAqua
        ]];
        return [best isEqualToString:NSAppearanceNameDarkAqua] ? dark : light;
    }];
}

+ (NSColor *)accent {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSAccent"
                                      dark:[NSColor colorWithSRGBRed:0.180 green:0.812 blue:0.730 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.043 green:0.533 blue:0.478 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)accentGlow {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [[self accent] colorWithAlphaComponent:0.42];
    });
    return color;
}

+ (NSColor *)onAccent {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSOnAccent"
                                      dark:[NSColor colorWithSRGBRed:0.02 green:0.15 blue:0.13 alpha:1.0]
                                     light:[NSColor whiteColor]];
    });
    return color;
}

+ (NSColor *)danger {
    return [NSColor systemRedColor];
}

+ (NSColor *)surface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSurface"
                                      dark:[NSColor colorWithSRGBRed:0.11 green:0.12 blue:0.14 alpha:0.96]
                                     light:[NSColor colorWithSRGBRed:0.96 green:0.97 blue:0.98 alpha:0.96]];
    });
    return color;
}

+ (NSColor *)elevatedSurface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSElevatedSurface"
                                      dark:[NSColor colorWithSRGBRed:0.14 green:0.15 blue:0.18 alpha:0.96]
                                     light:[NSColor colorWithSRGBRed:0.99 green:0.99 blue:1.00 alpha:0.96]];
    });
    return color;
}

+ (NSColor *)controlSurface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSControlSurface"
                                      dark:[NSColor colorWithSRGBRed:0.13 green:0.14 blue:0.17 alpha:0.96]
                                     light:[NSColor colorWithSRGBRed:0.95 green:0.96 blue:0.97 alpha:0.96]];
    });
    return color;
}

+ (NSColor *)pillSurface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSPillSurface"
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.055]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.045]];
    });
    return color;
}

+ (NSColor *)border {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSBorder"
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.14]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.12]];
    });
    return color;
}

+ (NSColor *)subtleBorder {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSubtleBorder"
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.08]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.06]];
    });
    return color;
}

+ (NSColor *)text {
    return [NSColor labelColor];
}

+ (NSColor *)mutedText {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSMutedText"
                                      dark:[NSColor colorWithSRGBRed:0.70 green:0.72 blue:0.76 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.35 green:0.37 blue:0.41 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)selectedToolBackground {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [[self accent] colorWithAlphaComponent:0.24];
    });
    return color;
}

+ (NSColor *)selectedToolBorder {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [[self accent] colorWithAlphaComponent:0.65];
    });
    return color;
}

+ (NSColor *)hoverBackground {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [[self accent] colorWithAlphaComponent:0.12];
    });
    return color;
}

+ (NSColor *)toastBackground {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [[NSColor colorWithSRGBRed:0.08 green:0.09 blue:0.11 alpha:1.0] colorWithAlphaComponent:0.90];
    });
    return color;
}

+ (NSColor *)toastText {
    return [NSColor whiteColor];
}

+ (NSColor *)badgeBackground {
    return [self accent];
}

+ (NSColor *)badgeText {
    return [self onAccent];
}

+ (CGFloat)selectionDimAlpha {
    return 0.46;
}

+ (NSVisualEffectView *)glassViewWithFrame:(NSRect)frame
                                  material:(NSVisualEffectMaterial)material
                              cornerRadius:(CGFloat)cornerRadius {
    NSVisualEffectView *effectView = [[NSVisualEffectView alloc] initWithFrame:frame];
    effectView.material = material;
    effectView.blendingMode = NSVisualEffectBlendingModeWithinWindow;
    effectView.state = NSVisualEffectStateActive;
    effectView.wantsLayer = YES;
    if (cornerRadius > 0) {
        effectView.layer.cornerRadius = cornerRadius;
        effectView.layer.masksToBounds = YES;
    }
    effectView.layer.borderWidth = 1.0;
    effectView.layer.borderColor = [self border].CGColor;
    return effectView;
}

@end
