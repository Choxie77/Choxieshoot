#import "CSTheme.h"
#import "ChoxieshootPreferences.h"

CGFloat const CSRadiusSmall = 5.0;
CGFloat const CSRadiusMedium = 7.0;
CGFloat const CSRadiusLarge = 10.0;

static BOOL gDark = YES;

static NSColor *Hex(uint32_t rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 0xFF) / 255.0
                               green:((rgb >> 8) & 0xFF) / 255.0
                                blue:(rgb & 0xFF) / 255.0
                               alpha:1.0];
}

static NSColor *Pick(uint32_t dark, uint32_t light) {
    return Hex(gDark ? dark : light);
}

/// White at `dark` opacity in dark mode, black at `light` opacity in light mode.
static NSColor *Ink(CGFloat dark, CGFloat light) {
    return gDark ? [NSColor colorWithWhite:1.0 alpha:dark] : [NSColor colorWithWhite:0.0 alpha:light];
}

@implementation CSTheme

+ (void)applyAppearancePreference {
    CSAppearance mode = (CSAppearance)[CSPrefs integerForKey:CSAppearanceKey];
    if (mode == CSAppearanceSystem) {
        NSApp.appearance = nil;
        NSAppearanceName best = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[
            NSAppearanceNameAqua, NSAppearanceNameDarkAqua
        ]];
        gDark = [best isEqualToString:NSAppearanceNameDarkAqua];
    } else {
        gDark = (mode != CSAppearanceLight);
        NSApp.appearance = [NSAppearance appearanceNamed:gDark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
    }
}

+ (BOOL)isDark { return gDark; }

+ (void)drawForView:(NSView *)view block:(NS_NOESCAPE dispatch_block_t)block {
    BOOL previous = gDark;
    NSAppearanceName best = [view.effectiveAppearance bestMatchFromAppearancesWithNames:@[
        NSAppearanceNameAqua, NSAppearanceNameDarkAqua
    ]];
    gDark = [best isEqualToString:NSAppearanceNameDarkAqua];
    block();
    gDark = previous;
}

+ (NSColor *)accent { return Pick(0x2BC4AE, 0x178272); }
+ (NSColor *)onAccent { return Pick(0x04211C, 0xFFFFFF); }
+ (NSColor *)videoAccent { return Pick(0xFF7A59, 0xCF4526); }
+ (NSColor *)onVideoAccent { return Pick(0x2B0D04, 0xFFFFFF); }
+ (NSColor *)danger { return Pick(0xF2555A, 0xC9303A); }
+ (NSColor *)success { return [self accent]; }
+ (NSColor *)warning { return Pick(0xF0B145, 0xA96F06); }

+ (NSColor *)surface { return Pick(0x0F1413, 0xF4F7F6); }
+ (NSColor *)controlSurface { return Pick(0x151B1A, 0xFFFFFF); }
+ (NSColor *)elevatedSurface { return Pick(0x1C2422, 0xFFFFFF); }
+ (NSColor *)pillSurface { return Ink(0.07, 0.055); }
+ (NSColor *)hoverBackground { return Ink(0.12, 0.095); }
+ (NSColor *)border { return Ink(0.13, 0.14); }
+ (NSColor *)subtleBorder { return Ink(0.07, 0.08); }
+ (NSColor *)text { return Pick(0xEFF4F3, 0x101615); }
+ (NSColor *)mutedText { return Pick(0x9AA8A5, 0x55625F); }
+ (NSColor *)selectedToolBackground { return [[self accent] colorWithAlphaComponent:gDark ? 0.18 : 0.13]; }

+ (NSColor *)hudSurface { return [Hex(0x121817) colorWithAlphaComponent:0.97]; }
+ (NSColor *)hudBorder { return [NSColor colorWithWhite:1.0 alpha:0.14]; }

+ (CGFloat)selectionDimAlpha { return 0.46; }

+ (CAMediaTimingFunction *)easeOutCurve {
    return [CAMediaTimingFunction functionWithControlPoints:0.23f :1.0f :0.32f :1.0f];
}

+ (nullable NSImage *)symbol:(NSString *)name size:(CGFloat)pointSize weight:(NSFontWeight)weight {
    NSImage *base = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    return [base imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight]];
}

+ (nullable NSImage *)tintedSymbol:(NSString *)symbolName
                         pointSize:(CGFloat)pointSize
                            weight:(NSFontWeight)weight
                             color:(NSColor *)color {
    NSImage *symbol = [self symbol:symbolName size:pointSize weight:weight];
    if (symbol == nil) {
        return nil;
    }
    return [NSImage imageWithSize:symbol.size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [symbol drawInRect:rect];
        [color setFill];
        NSRectFillUsingOperation(rect, NSCompositingOperationSourceIn);
        return YES;
    }];
}

@end
