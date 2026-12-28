#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class EditorWindow;
@class CanvasView;
@class CSTextRecognitionResult;

typedef void (^EditorWindowCloseBlock)(EditorWindow *window);

/// The screenshot with drawing tools under it. Floats above other windows unless unpinned.
@interface EditorWindow : NSPanel

- (instancetype)initWithScreenRect:(NSRect)screenRect image:(NSImage *)image;

@property (nonatomic, copy, nullable) EditorWindowCloseBlock onClose;
@property (nonatomic, copy, nullable) void (^onNewCapture)(void);
/// The picture was copied and the window is about to close.
@property (nonatomic, copy, nullable) void (^onCopied)(NSImage *image);
@property (nonatomic) BOOL pinnedOnTop;
@property (nonatomic, strong, readonly) CanvasView *canvasView;
@property (nonatomic, readonly) BOOL ocrInProgress;

- (void)minimizeWindow:(nullable id)sender;
- (void)showToast:(NSString *)message duration:(NSTimeInterval)duration;
/// Puts the finished picture on the clipboard and closes, ready to paste where you were.
- (void)copyAndClose;
/// Saves this screenshot directly to the persistent Library without opening the browser.
- (void)saveToLibrary:(nullable id)sender;
/// Opens this screenshot in the local Browser Studio (Photo adjustments, layers, mockups, share links).
- (void)openInBrowserStudio:(nullable id)sender;

/// Writes the annotated picture. The file extension picks PNG or JPEG.
- (BOOL)saveCompositeToURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;

/// Exposed for automated tests; equivalent to pressing the toolbar buttons.
- (void)openTextRecognizerForTesting;
- (void)openTextRecognizerWithCompletion:(nullable void (^)(BOOL foundText))completion;
- (void)openTextRecognizerAutoCopy:(BOOL)autoCopy completion:(nullable void (^)(BOOL foundText))completion;
- (void)presentPrecomputedOCRResult:(CSTextRecognitionResult *)result;
- (BOOL)isOCRBusyForTesting;
- (void)cancelTextRecognition;
- (void)toggleTextRecognizer;
- (void)selectOCRBlockIndexesForTesting:(NSIndexSet *)indexes;
- (void)selectOCRTextRangeForTesting:(NSRange)range;
- (void)copySelectedOCRTextForTesting;
- (void)copyDetectedBarcodeForTesting;
- (void)copyRecognizedTextForTesting;
- (void)copyImageForTesting;
- (void)showToastForTesting:(NSString *)message;
- (void)showColorInspectorForTesting:(NSColor *)color;
- (void)showTextToolForTesting;
- (void)addSampleTextForTesting;
- (void)selectToolForTesting:(NSInteger)toolType;
- (NSRect)activePopupScreenFrameForTesting;
- (NSRect)canvasScreenFrameForTesting;

@end

NS_ASSUME_NONNULL_END
