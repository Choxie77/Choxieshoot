#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Whether this copy of the app may read the screen.
///
/// CGPreflightScreenCaptureAccess answers "no" for builds without a Developer ID even while capture works, so a
/// "no" is double-checked by reading a few pixels of another app's window.
@interface ScreenPermission : NSObject

+ (BOOL)isGranted;
/// Forget the cached answer, for example after a visit to System Settings.
+ (void)invalidate;
/// Shows the system prompt and opens the right page in System Settings.
+ (void)request;
+ (void)openSettings;
/// Clears the entry macOS keeps for older builds, which can look enabled while blocking this one.
+ (void)resetEntry;

@end

NS_ASSUME_NONNULL_END
