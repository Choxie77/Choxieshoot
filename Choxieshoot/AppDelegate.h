#import <Cocoa/Cocoa.h>
#import "CaptureOverlay.h"

NS_ASSUME_NONNULL_BEGIN

@class EditorWindow;
@class VideoPreviewWindow;

@interface AppDelegate : NSObject <NSApplicationDelegate>

- (void)beginCapture:(CSCaptureMode)mode;
/// What happens after an area was picked. Public for tests.
- (void)handleCaptureResult:(CSCaptureResult *)result;
- (VideoPreviewWindow *)openVideoEditorWithURL:(NSURL *)url screenRect:(NSRect)screenRect;

@property (nonatomic, readonly) NSArray<EditorWindow *> *editors;
@property (nonatomic, strong, readonly, nullable) CaptureOverlay *overlay;

// Menu, launcher and shortcut actions
- (void)takeScreenshot:(nullable id)sender;
- (void)captureFullScreen:(nullable id)sender;
- (void)captureLastArea:(nullable id)sender;
- (void)takeDelayedScreenshot:(nullable id)sender;
- (void)captureText:(nullable id)sender;
- (void)recordVideo:(nullable id)sender;
- (void)recordFaceCamFullScreen:(nullable id)sender;
- (void)openCreatorSettings:(nullable id)sender;
- (void)openVideo:(nullable id)sender;
- (void)openStudioLibrary:(nullable id)sender;
- (void)toggleClipboardHistory:(nullable id)sender;
- (void)showLauncher:(nullable id)sender;
- (void)showPreferences:(nullable id)sender;
- (void)grantPermission:(nullable id)sender;
- (void)resetPermission:(nullable id)sender;
- (void)relaunch:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
