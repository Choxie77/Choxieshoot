#import "CSTheme.h"
#import "ChoxieshootPreferences.h"

CGFloat const CSRadiusSmall = 6.0;
CGFloat const CSRadiusMedium = 8.0;
CGFloat const CSRadiusLarge = 12.0;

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

+ (NSColor *)accent { return Pick(0x20CBB3, 0x0B7263); }
+ (NSColor *)onAccent { return Pick(0x031C18, 0xFFFFFF); }
+ (NSColor *)videoAccent { return Pick(0xFF6B4A, 0xBF3617); }
+ (NSColor *)onVideoAccent { return Pick(0x210701, 0xFFFFFF); }
+ (NSColor *)danger { return Pick(0xF8696E, 0xB8252E); }
+ (NSColor *)success { return [self accent]; }
+ (NSColor *)warning { return Pick(0xF2BA54, 0x8F5C00); }

+ (NSColor *)surface { return Pick(0x0C1010, 0xF2F6F5); }
+ (NSColor *)canvasBackdrop { return Pick(0x070909, 0xE6ECEB); }
+ (NSColor *)controlSurface { return Pick(0x141919, 0xFFFFFF); }
+ (NSColor *)elevatedSurface { return Pick(0x1B2121, 0xFFFFFF); }
+ (NSColor *)pillSurface { return Ink(0.085, 0.065); }
+ (NSColor *)hoverBackground { return Ink(0.135, 0.105); }
+ (NSColor *)border { return Ink(0.165, 0.18); }
+ (NSColor *)subtleBorder { return Ink(0.10, 0.11); }
+ (NSColor *)specularHighlight { return Ink(0.10, 0.90); }
+ (NSColor *)text { return Pick(0xF5F8F7, 0x0D1413); }
+ (NSColor *)mutedText { return Pick(0x9CAEA9, 0x495855); }
+ (NSColor *)selectedToolBackground { return [[self accent] colorWithAlphaComponent:gDark ? 0.22 : 0.14]; }

+ (NSColor *)hudSurface { return [Hex(0x0D1111) colorWithAlphaComponent:0.96]; }
+ (NSColor *)hudBorder { return [NSColor colorWithWhite:1.0 alpha:0.13]; }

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
