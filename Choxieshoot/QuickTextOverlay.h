#import <Cocoa/Cocoa.h>
#import "TextRecognizer.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSQuickTextMode) {
    CSQuickTextModeLines = 0,
    CSQuickTextModeWords = 1
};

/// Lightweight, non-activating Quick Text Scanner overlay.
/// Runs fast in-process OCR immediately, lets users hover & click any line or word
/// (or click All / drag-select), auto-copies without opening EditorWindow, and shows a compact pill.
@interface QuickTextOverlay : NSObject

@property (nonatomic, copy, nullable) void (^onOpenInEditor)(NSImage *image, NSRect screenRect, CSTextRecognitionResult * _Nullable result);
@property (nonatomic, copy, nullable) void (^onClose)(void);
@property (nonatomic) CSQuickTextMode selectionMode;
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
