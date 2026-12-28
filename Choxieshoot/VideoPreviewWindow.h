#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>
#import "VideoCropOverlayView.h"
#import "VideoEditorEngine.h"
#import "VideoTimelineView.h"

NS_ASSUME_NONNULL_BEGIN

@class VideoPreviewWindow;

/// Video editor: split and remove parts, crop, rotate, change speed, mute, and export to MP4 or GIF.
/// The player always shows the cropped and rotated result, except while the crop box is open.
@interface VideoPreviewWindow : NSWindow

- (instancetype)initWithScreenRect:(NSRect)screenRect videoURL:(NSURL *)videoURL;

/// Switches to another file. Returns NO if it is not a readable video.
- (BOOL)loadVideoURL:(NSURL *)newURL;

@property (nonatomic, readonly) NSURL *videoURL;
/// A new recording that lives in the temporary folder. Closing without saving asks first.
@property (nonatomic) BOOL isUnsavedRecording;
@property (nonatomic, copy, nullable) void (^onClose)(VideoPreviewWindow *window);
@property (nonatomic, copy, nullable) void (^onNewRecording)(void);

@property (nonatomic, readonly) VideoTimelineView *timeline;
@property (nonatomic, readonly) VideoCropOverlayView *cropOverlay;
@property (nonatomic, readonly) NSSize videoSize;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) BOOL isCropping;
@property (nonatomic, readonly) BOOL isExporting;

/// The current edit, as it will be exported. Setting it can be undone.
@property (nonatomic, copy) CSVideoEdit *edit;
- (void)undoEdit;
- (void)redoEdit;

- (void)exportToURL:(NSURL *)destination completion:(nullable CSExportCompletion)completion;
- (void)exportGifToURL:(NSURL *)destination completion:(nullable CSExportCompletion)completion;
- (void)cancelExport;

// Menu and shortcut actions
- (void)splitAtPlayhead:(nullable id)sender;
- (void)removeOrRestorePiece:(nullable id)sender;
- (void)trimStartToPlayhead:(nullable id)sender;
- (void)trimEndToPlayhead:(nullable id)sender;
- (void)toggleCropMode:(nullable id)sender;
- (void)rotateClicked:(nullable id)sender;
- (void)copyClicked:(nullable id)sender;
- (void)saveClicked:(nullable id)sender;
- (void)saveToLibrary:(nullable id)sender;
- (void)openInBrowserStudio:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
