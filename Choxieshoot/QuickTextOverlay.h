#import <Cocoa/Cocoa.h>
#import "TextRecognizer.h"

NS_ASSUME_NONNULL_BEGIN

/// Lightweight, non-activating Quick Text Scanner overlay.
/// Runs in-process OCR immediately, highlights detected blocks right on screen,
/// auto-copies the text without opening EditorWindow, and displays a compact result pill.
@interface QuickTextOverlay : NSObject

@property (nonatomic, copy, nullable) void (^onOpenInEditor)(NSImage *image, NSRect screenRect, CSTextRecognitionResult * _Nullable result);
@property (nonatomic, copy, nullable) void (^onClose)(void);
@property (nonatomic, readonly, nullable) CSTextRecognitionResult *result;
@property (nonatomic, readonly) BOOL isVisible;

- (instancetype)initWithScreenRect:(NSRect)screenRect image:(NSImage *)image;
- (void)startAndPresent;
- (void)dismiss;

/// Testing helpers for visual inspection and overlap checks.
- (void)presentResultForTesting:(CSTextRecognitionResult *)result;
- (NSView *)regionOverlayViewForTesting;
- (NSView *)resultPillViewForTesting;

@end

NS_ASSUME_NONNULL_END
