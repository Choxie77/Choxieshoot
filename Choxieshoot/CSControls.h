#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSButtonKind) {
    CSButtonKindPlain = 0,   ///< Neutral machined fill
    CSButtonKindPrimary,     ///< Accent fill. One per window.
    CSButtonKindGhost,       ///< No fill until hovered
    CSButtonKindStudio       ///< High-contrast bordered accent CTA for Browser Studio
};

/// Flat push button: optional symbol, optional title, optional shortcut hint.
@interface CSButton : NSButton

+ (instancetype)buttonWithTitle:(nullable NSString *)title
                         symbol:(nullable NSString *)symbol
                           kind:(CSButtonKind)kind
                         target:(nullable id)target
                         action:(nullable SEL)action;

@property (nonatomic) CSButtonKind kind;
@property (nonatomic, copy, nullable) NSString *symbolName;
@property (nonatomic, copy, nullable) NSString *hint;      ///< Right-aligned, e.g. "⌘S"
@property (nonatomic, strong, nullable) NSColor *accentColor;
@property (nonatomic, strong, nullable) NSColor *onAccentColor;
@property (nonatomic) BOOL active;                          ///< Shown in the accent colour while on
@property (nonatomic) BOOL alignsLeft;
@property (nonatomic) CGFloat symbolSize;

/// Width that fits the content.
- (CGFloat)fittingWidth;

@end

/// Pop-up menu that looks like the other controls.
@interface CSPopUp : CSButton
@property (nonatomic, copy) NSArray<NSString *> *items;
@property (nonatomic) NSInteger selectedIndex;
@property (nonatomic, copy, nullable) void (^onSelect)(NSInteger index);
@end

/// On/off switch in the app's accent colour.
@interface CSToggle : NSButton
+ (instancetype)toggleWithTarget:(nullable id)target action:(nullable SEL)action;
@property (nonatomic) BOOL on;
@property (nonatomic, strong, nullable) NSColor *accentColor;
@end

/// Checkbox in the app's accent colour.
@interface CSCheck : NSButton
+ (instancetype)checkWithTitle:(NSString *)title target:(nullable id)target action:(nullable SEL)action;
@end

/// Row of mutually exclusive choices.
@interface CSSegments : NSView
@property (nonatomic, copy) NSArray<NSString *> *labels;
@property (nonatomic) NSInteger selectedIndex;
@property (nonatomic, strong, nullable) NSColor *accentColor;
@property (nonatomic, copy, nullable) void (^onSelect)(NSInteger index);
- (CGFloat)fittingWidth;
@end

@interface CSControls : NSObject

+ (NSTextField *)labelWithString:(NSString *)string
                            size:(CGFloat)size
                          weight:(NSFontWeight)weight
                           color:(NSColor *)color;
+ (NSView *)fillViewWithFrame:(NSRect)frame color:(NSColor *)color;

/// Short message near the bottom of `view`. Replaces the one already showing.
+ (void)showToast:(NSString *)message inView:(NSView *)view bottom:(CGFloat)bottom duration:(NSTimeInterval)duration;

@end

NS_ASSUME_NONNULL_END
