#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Home window: start a capture, and fix Screen Recording access if macOS has not allowed it yet.
@interface LauncherWindow : NSPanel

/// Buttons send the capture actions declared in AppDelegate.h to `target`.
- (instancetype)initWithTarget:(id)target delaySeconds:(NSInteger)delaySeconds;

- (void)setPermissionGranted:(BOOL)granted;
/// Draws attention to the permission card.
- (void)highlightPermission;

@property (nonatomic, copy, nullable) void (^onClose)(void);

@end

NS_ASSUME_NONNULL_END
