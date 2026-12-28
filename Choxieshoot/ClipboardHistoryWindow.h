#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Lightweight standalone Windows Win+V-style clipboard overlay.
/// Floats near the cursor without activating the full Choxieshoot app.
@interface ClipboardHistoryWindow : NSPanel

@property (nonatomic, copy, nullable) void (^onClose)(void);
@property (nonatomic, copy, nullable) void (^onOpenSettings)(void);
@property (nonatomic, copy, nullable) void (^onOpenImageInEditor)(NSImage *image, NSString *title);
@property (nonatomic, copy, nullable) void (^onOpenVideoInEditor)(NSURL *videoURL);
@property (nonatomic, copy, nullable) void (^onCopiedItem)(void);

- (void)showNearCursor;
- (void)reloadItems;
- (void)focusSearchField;
- (BOOL)isNonActivatingOverlay;

@end

NS_ASSUME_NONNULL_END
