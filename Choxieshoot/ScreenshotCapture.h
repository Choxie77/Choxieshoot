#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Capture the region of the screen described by an AppKit screen rectangle
/// (bottom-left origin, global screen coordinates).
/// Returns nil when the system refuses to hand back pixels.
NSImage * _Nullable CaptureScreenRect(NSRect screenRect);

/// Capture the region of the screen strictly below a given window (e.g. SelectionWindow)
/// so the overlay does not need to order out and risk switching active Spaces before capture.
NSImage * _Nullable CaptureScreenRectBelowWindow(NSRect screenRect, CGWindowID belowWindowID);

/// Capture the full main display (used by the --selftest mode).
NSImage * _Nullable CaptureMainScreen(void);

/// Captures a frozen snapshot of `screen` including wallpaper, menu bar, Dock,
/// and any open context/dropdown menus, while excluding Choxieshoot's own windows.
/// Caller owns the returned CGImageRef (CFRelease).
CGImageRef _Nullable CaptureDisplayFrozenExcludingSelf(NSScreen *screen) CF_RETURNS_RETAINED;

/// Crops a tight standalone NSImage for `cropScreenRect` from a dictionary mapping
/// [NSValue valueWithRect:screen.frame] -> (__bridge id)CGImageRef.
/// Draws into a tight bitmap context so the full-screen CGImageRefs are NOT retained.
NSImage * _Nullable CropTightNSImageFromFrozenImages(NSDictionary<NSValue *, id> *frozenImagesByScreenRect,
                                                     NSRect cropScreenRect);

NS_ASSUME_NONNULL_END
