#import <Cocoa/Cocoa.h>
#import "CSShortcut.h"

NS_ASSUME_NONNULL_BEGIN

/// Click, then press a key combination. Delete clears it, Esc leaves it alone.
@interface ShortcutRecorderView : NSView

@property (nonatomic, strong, nullable) CSShortcut *shortcut;
/// Called with nil when the user clears the shortcut.
@property (nonatomic, copy, nullable) void (^onShortcutChange)(CSShortcut * _Nullable shortcut);

@end

NS_ASSUME_NONNULL_END
