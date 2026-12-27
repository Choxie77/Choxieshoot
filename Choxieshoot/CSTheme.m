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

+ (NSColor *)accent { return Pick(0x20CBB3, 0x0E8473); }
+ (NSColor *)onAccent { return Pick(0x031D19, 0xFFFFFF); }
+ (NSColor *)videoAccent { return Pick(0xFF6B4A, 0xD44221); }
+ (NSColor *)onVideoAccent { return Pick(0x2B0A02, 0xFFFFFF); }
+ (NSColor *)danger { return Pick(0xF2555A, 0xC9303A); }
+ (NSColor *)success { return [self accent]; }
+ (NSColor *)warning { return Pick(0xF0B145, 0xA96F06); }

+ (NSColor *)surface { return Pick(0x0B0E0E, 0xF3F6F6); }
+ (NSColor *)canvasBackdrop { return Pick(0x070909, 0xE5EAE9); }
+ (NSColor *)controlSurface { return Pick(0x111515, 0xFFFFFF); }
+ (NSColor *)elevatedSurface { return Pick(0x171C1C, 0xFFFFFF); }
+ (NSColor *)pillSurface { return Ink(0.065, 0.05); }
+ (NSColor *)hoverBackground { return Ink(0.115, 0.088); }
+ (NSColor *)border { return Ink(0.135, 0.14); }
+ (NSColor *)subtleBorder { return Ink(0.075, 0.085); }
+ (NSColor *)specularHighlight { return Ink(0.09, 0.85); }
+ (NSColor *)text { return Pick(0xF2F6F5, 0x0E1413); }
+ (NSColor *)mutedText { return Pick(0x96A4A1, 0x52605D); }
+ (NSColor *)selectedToolBackground { return [[self accent] colorWithAlphaComponent:gDark ? 0.2 : 0.13]; }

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
