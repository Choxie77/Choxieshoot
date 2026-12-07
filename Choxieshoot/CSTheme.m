#import "CSTheme.h"

CGFloat const CSSpace4 = 4.0;
CGFloat const CSSpace8 = 8.0;
CGFloat const CSSpace12 = 12.0;
CGFloat const CSSpace16 = 16.0;
CGFloat const CSSpace24 = 24.0;

CGFloat const CSRadiusSmall = 4.0;
CGFloat const CSRadiusMedium = 6.0;
CGFloat const CSRadiusLarge = 10.0;
CGFloat const CSRadiusXL = 12.0;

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
        // Choxie Periwinkle: #7C8FE8 on dark, #4458CF on light (5.5:1+ contrast)
        color = [self dynamicColorWithName:@"CSAccent"
                                      dark:[NSColor colorWithSRGBRed:0.486 green:0.561 blue:0.910 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.267 green:0.345 blue:0.812 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)accentGlow {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [[self accent] colorWithAlphaComponent:0.35];
    });
    return color;
}

+ (NSColor *)onAccent {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSOnAccent"
                                      dark:[NSColor colorWithSRGBRed:0.039 green:0.039 blue:0.047 alpha:1.0]
                                     light:[NSColor whiteColor]];
    });
    return color;
}

+ (NSColor *)danger {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSDanger"
                                      dark:[NSColor colorWithSRGBRed:0.898 green:0.282 blue:0.302 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.851 green:0.220 blue:0.243 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)success {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSuccess"
                                      dark:[NSColor colorWithSRGBRed:0.188 green:0.643 blue:0.424 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.137 green:0.529 blue:0.337 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)warning {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSWarning"
                                      dark:[NSColor colorWithSRGBRed:0.898 green:0.624 blue:0.141 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.776 green:0.498 blue:0.071 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)surface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSurface"
                                      dark:[NSColor colorWithSRGBRed:0.039 green:0.039 blue:0.047 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.965 green:0.965 blue:0.957 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)elevatedSurface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSElevatedSurface"
                                      dark:[NSColor colorWithSRGBRed:0.086 green:0.086 blue:0.106 alpha:1.0]
                                     light:[NSColor whiteColor]];
    });
    return color;
}

+ (NSColor *)controlSurface {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSControlSurface"
                                      dark:[NSColor colorWithSRGBRed:0.067 green:0.067 blue:0.082 alpha:1.0]
                                     light:[NSColor colorWithSRGBRed:0.937 green:0.937 blue:0.929 alpha:1.0]];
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
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.16]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.16]];
    });
    return color;
}

+ (NSColor *)subtleBorder {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSubtleBorder"
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.09]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.08]];
    });
    return color;
}

+ (NSColor *)text {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSText"
                                      dark:[NSColor whiteColor]
                                     light:[NSColor colorWithSRGBRed:0.039 green:0.039 blue:0.047 alpha:1.0]];
    });
    return color;
}

+ (NSColor *)mutedText {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSMutedText"
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.64]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.64]];
    });
    return color;
}

+ (NSColor *)selectedToolBackground {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSelectedToolBg"
                                      dark:[NSColor colorWithSRGBRed:0.486 green:0.561 blue:0.910 alpha:0.22]
                                     light:[NSColor colorWithSRGBRed:0.267 green:0.345 blue:0.812 alpha:0.14]];
    });
    return color;
}

+ (NSColor *)selectedToolBorder {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSSelectedToolBorder"
                                      dark:[NSColor colorWithSRGBRed:0.486 green:0.561 blue:0.910 alpha:0.65]
                                     light:[NSColor colorWithSRGBRed:0.267 green:0.345 blue:0.812 alpha:0.55]];
    });
    return color;
}

+ (NSColor *)hoverBackground {
    static NSColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [self dynamicColorWithName:@"CSHoverBg"
                                      dark:[NSColor colorWithWhite:1.0 alpha:0.08]
                                     light:[NSColor colorWithWhite:0.0 alpha:0.06]];
    });
    return color;
}

+ (NSColor *)toastBackground {
    return [self elevatedSurface];
}

+ (NSColor *)toastText {
    return [self text];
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

+ (CAMediaTimingFunction *)easeOutCurve {
    static CAMediaTimingFunction *curve = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        curve = [CAMediaTimingFunction functionWithControlPoints:0.23f :1.0f :0.32f :1.0f];
    });
    return curve;
}

+ (nullable NSImage *)tintedSymbol:(NSString *)symbolName
                         pointSize:(CGFloat)pointSize
                            weight:(NSFontWeight)weight
                             color:(NSColor *)color {
    NSImage *base = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    if (base == nil) {
        return nil;
    }
    NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
    NSImage *configured = [base imageWithSymbolConfiguration:cfg] ?: base;
    NSSize sz = configured.size;
    if (sz.width < 1.0 || sz.height < 1.0) {
        sz = NSMakeSize(pointSize + 4.0, pointSize + 4.0);
    }
    NSImage *tinted = [NSImage imageWithSize:sz flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
        [configured drawInRect:dstRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
        [color setFill];
        NSRectFillUsingOperation(dstRect, NSCompositingOperationSourceAtop);
        return YES;
    }];
    return tinted;
}

+ (NSView *)glassViewWithFrame:(NSRect)frame
                      material:(NSVisualEffectMaterial)material
                  cornerRadius:(CGFloat)cornerRadius {
    (void)material;
    NSView *surfaceView = [[NSView alloc] initWithFrame:frame];
    surfaceView.wantsLayer = YES;
    surfaceView.layer.backgroundColor = [self elevatedSurface].CGColor;
    if (cornerRadius > 0) {
        surfaceView.layer.cornerRadius = cornerRadius;
        surfaceView.layer.masksToBounds = YES;
    }
    surfaceView.layer.borderWidth = 1.0;
    surfaceView.layer.borderColor = [self border].CGColor;
    return surfaceView;
}

@end
