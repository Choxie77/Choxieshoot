#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Dark HUD popover shown from the Video capture overlay bar for picking camera, mic, audio output,
/// and customizing the face cam bubble before recording starts.
@interface CSVideoSettingsPanel : NSPanel

@property (nonatomic, copy, nullable) dispatch_block_t onChanged;
@property (nonatomic, copy, nullable) dispatch_block_t onOpenCreatorSettings;
@property (nonatomic, copy, nullable) dispatch_block_t onClose;

- (void)reloadDevicesAndState;
- (void)showBelowScreenRect:(NSRect)anchorRect onScreen:(NSScreen *)screen;
- (void)hidePanel;

@end

NS_ASSUME_NONNULL_END
