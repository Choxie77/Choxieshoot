#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Lightweight floating panel for browsing, searching, pasting, and promoting
/// recent clipboard entries to the Choxieshoot Library.
@interface ClipboardHistoryWindow : NSPanel

@property (nonatomic, copy, nullable) void (^onClose)(void);
@property (nonatomic, copy, nullable) void (^onOpenSettings)(void);
@property (nonatomic, copy, nullable) void (^onOpenImageInEditor)(NSImage *image, NSString *title);
@property (nonatomic, copy, nullable) void (^onOpenVideoInEditor)(NSURL *videoURL);
@property (nonatomic, copy, nullable) void (^onCopiedItem)(void);

- (void)reloadItems;
- (void)focusSearchField;

@end

NS_ASSUME_NONNULL_END
