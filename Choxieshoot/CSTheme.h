#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT CGFloat const CSRadiusSmall;
FOUNDATION_EXPORT CGFloat const CSRadiusMedium;
FOUNDATION_EXPORT CGFloat const CSRadiusLarge;

/// Colour roles for the whole app. Screenshots are Choxie green, anything to do
/// with video is coral, so you can always tell which mode you are in.
///
/// Every call returns a concrete colour for the current light/dark setting, so
/// `.CGColor` is safe to hand to a layer.
@interface CSTheme : NSObject

/// Reads the Appearance setting and applies it to the app. Call at launch and when it changes.
+ (void)applyAppearancePreference;
+ (BOOL)isDark;
/// Runs `block` with colours that suit the view's own appearance. For controls that also sit on dark HUDs.
+ (void)drawForView:(NSView *)view block:(NS_NOESCAPE dispatch_block_t)block;

+ (NSColor *)accent;            ///< Choxie green (#2BC4AE on dark, #178272 on light)
+ (NSColor *)onAccent;          ///< Text and icons on top of `accent`
+ (NSColor *)videoAccent;       ///< Coral used for recording and the video editor
+ (NSColor *)onVideoAccent;
+ (NSColor *)danger;            ///< Destructive actions only
+ (NSColor *)success;
+ (NSColor *)warning;           ///< Paused, or needs attention

+ (NSColor *)surface;           ///< Window body
+ (NSColor *)canvasBackdrop;    ///< Deep darkroom backdrop behind edited media
+ (NSColor *)controlSurface;    ///< Header and toolbar strips
+ (NSColor *)elevatedSurface;   ///< Popovers, cards, toasts
+ (NSColor *)pillSurface;       ///< Fill of a resting control
+ (NSColor *)hoverBackground;
+ (NSColor *)border;
+ (NSColor *)subtleBorder;
+ (NSColor *)specularHighlight; ///< Top inner edge catching light on machined surfaces
+ (NSColor *)text;
+ (NSColor *)mutedText;
+ (NSColor *)selectedToolBackground;

/// Surface for things that float over other apps. Dark in both appearances.
+ (NSColor *)hudSurface;
+ (NSColor *)hudBorder;

+ (CGFloat)selectionDimAlpha;
+ (CAMediaTimingFunction *)easeOutCurve;

+ (nullable NSImage *)symbol:(NSString *)name size:(CGFloat)pointSize weight:(NSFontWeight)weight;
+ (nullable NSImage *)tintedSymbol:(NSString *)symbolName
                         pointSize:(CGFloat)pointSize
                            weight:(NSFontWeight)weight
                             color:(NSColor *)color;

@end

NS_ASSUME_NONNULL_END
