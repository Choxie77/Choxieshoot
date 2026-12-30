#import <Cocoa/Cocoa.h>

@class CSVideoSettingsPanel;
@class FaceCamBubbleWindow;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSCaptureMode) {
    CSCaptureModeScreenshot = 0,
    CSCaptureModeVideo = 1,
    CSCaptureModeText = 2      ///< Copies the words in the area instead of the picture
};

@interface CSCaptureResult : NSObject
@property (nonatomic) CSCaptureMode mode;
/// AppKit screen coordinates.
@property (nonatomic) NSRect screenRect;
/// The captured pixels. Nil for video, or when Screen Recording is not allowed.
@property (nonatomic, strong, nullable) NSImage *image;
/// Live face cam bubble handed off from the Video overlay to the recorder.
@property (nonatomic, strong, nullable) FaceCamBubbleWindow *faceCamWindow;
@end

/// Dims every screen and lets the user drag an area, click a window, or take the whole screen.
///
/// For pictures the screen is frozen first, so open menus and tooltips stay put. The completion runs exactly
/// once, with nil if the user cancelled.
@interface CaptureOverlay : NSObject

- (instancetype)initWithMode:(CSCaptureMode)mode
                  completion:(void (^)(CSCaptureResult * _Nullable result))completion;

@property (nonatomic) CSCaptureMode mode;
/// The area used by the "last area" shortcut (R). NSZeroRect if there is none.
@property (nonatomic) NSRect lastArea;
/// Optional action triggered from the Video bar's full-frame background face cam button.
@property (nonatomic, copy, nullable) dispatch_block_t onRequestFullFrameFaceCam;
/// Optional action triggered from the Video Devices popover's Creator button.
@property (nonatomic, copy, nullable) dispatch_block_t onRequestCreatorSettings;

- (void)show;
- (void)cancel;
/// Finishes with this area, as if the user had dragged it.
- (void)finishWithScreenRect:(NSRect)screenRect;
- (void)toggleVideoSettings;

@property (nonatomic, readonly) NSArray<NSWindow *> *windows;
@property (nonatomic, readonly, nullable) CSVideoSettingsPanel *videoSettingsPanel;
@property (nonatomic, readonly, nullable) FaceCamBubbleWindow *faceCamWindow;

@end

/// Grabs an area right now, without showing anything. Nil without permission.
NSImage * _Nullable CSCaptureArea(NSRect screenRect);

NS_ASSUME_NONNULL_END
