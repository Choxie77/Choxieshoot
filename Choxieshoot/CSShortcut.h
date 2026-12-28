#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// What a global shortcut does. The raw values are stored, so do not renumber them.
typedef NS_ENUM(NSInteger, CSHotKeyAction) {
    CSHotKeyActionArea = 0,
    CSHotKeyActionFullScreen = 1,
    CSHotKeyActionVideo = 2,
    CSHotKeyActionText = 3,
    CSHotKeyActionLastArea = 4,
    CSHotKeyActionClipboardHistory = 5,
    CSHotKeyActionOpenLibrary = 6,
    CSHotKeyActionCount = 7
};

/// A global shortcut (virtual key code + Carbon modifier mask).
@interface CSShortcut : NSObject

@property (nonatomic) unsigned short keyCode;
@property (nonatomic) UInt32 carbonModifiers;

+ (instancetype)defaultShortcut;
/// The shortcut for an action, or nil if it has none. Only area capture has one out of the box.
+ (nullable instancetype)shortcutForAction:(CSHotKeyAction)action;
/// Pass nil to remove it.
+ (void)setShortcut:(nullable CSShortcut *)shortcut forAction:(CSHotKeyAction)action;
+ (NSString *)titleForAction:(CSHotKeyAction)action;
+ (instancetype)shortcutWithKeyCode:(unsigned short)keyCode modifiers:(UInt32)modifiers;

- (NSString *)displayString;
- (BOOL)isValid;
/// For showing the shortcut next to a menu item. Empty for keys menus cannot show.
- (NSString *)menuKeyEquivalent;
- (NSEventModifierFlags)menuModifiers;

+ (NSString *)keyNameForKeyCode:(unsigned short)keyCode;
+ (UInt32)carbonModifiersFromEventFlags:(NSEventModifierFlags)flags;
+ (BOOL)isFunctionKeyCode:(unsigned short)keyCode;

@end

NS_ASSUME_NONNULL_END
