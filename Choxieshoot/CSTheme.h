#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

// 4pt / 8pt spacing scale
FOUNDATION_EXPORT CGFloat const CSSpace4;
FOUNDATION_EXPORT CGFloat const CSSpace8;
FOUNDATION_EXPORT CGFloat const CSSpace12;
FOUNDATION_EXPORT CGFloat const CSSpace16;
FOUNDATION_EXPORT CGFloat const CSSpace24;

// Architectural corner radius scale
FOUNDATION_EXPORT CGFloat const CSRadiusSmall;
FOUNDATION_EXPORT CGFloat const CSRadiusMedium;
FOUNDATION_EXPORT CGFloat const CSRadiusLarge;
FOUNDATION_EXPORT CGFloat const CSRadiusXL;

/// Semantic colour roles, motion curves, and lightweight drawing helpers for Choxieshoot.
@interface CSTheme : NSObject

+ (NSColor *)accent;          // Choxie Periwinkle (#7C8FE8 dark / #4458CF light)
+ (NSColor *)accentGlow;      // Subtle accent wash
+ (NSColor *)onAccent;        // High-contrast text/icon on accent (#000 dark / #FFF light)
+ (NSColor *)danger;          // Destructive / recording (#E5484D dark / #D9383E light)
+ (NSColor *)success;         // Granted / ready (#30A46C dark / #238756 light)
+ (NSColor *)warning;         // Paused / caution (#E59F24 dark / #C67F12 light)
+ (NSColor *)surface;         // Window body surface
+ (NSColor *)elevatedSurface; // Floating card / HUD surface
+ (NSColor *)controlSurface;  // Toolbar / header surface
+ (NSColor *)pillSurface;     // Recessed container background
+ (NSColor *)border;          // Hairline border (16%)
+ (NSColor *)subtleBorder;    // Soft hairline divider (8-9%)
+ (NSColor *)text;            // Primary text
+ (NSColor *)mutedText;       // Secondary text (64%)
+ (NSColor *)selectedToolBackground;
+ (NSColor *)selectedToolBorder;
+ (NSColor *)hoverBackground;
+ (NSColor *)toastBackground;
+ (NSColor *)toastText;
+ (NSColor *)badgeBackground;
+ (NSColor *)badgeText;

+ (CGFloat)selectionDimAlpha;

/// Exponential ease-out curve (0.23, 1.0, 0.32, 1.0) for snappy UI feedback.
+ (CAMediaTimingFunction *)easeOutCurve;

/// Draws a crisp tinted SF Symbol image for custom-drawn views without extra NSImageView layers.
+ (nullable NSImage *)tintedSymbol:(NSString *)symbolName
                         pointSize:(CGFloat)pointSize
                            weight:(NSFontWeight)weight
                             color:(NSColor *)color;

/// Legacy helper retained for compatibility; returns a lightweight solid layer-backed surface view.
+ (NSView *)glassViewWithFrame:(NSRect)frame
                      material:(NSVisualEffectMaterial)material
                  cornerRadius:(CGFloat)cornerRadius;

@end

NS_ASSUME_NONNULL_END
