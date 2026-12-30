#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSAppearance) {
    CSAppearanceDark = 0,
    CSAppearanceSystem = 1,
    CSAppearanceLight = 2
};

/// What happens the moment you let go of the mouse.
typedef NS_ENUM(NSInteger, CSAfterCapture) {
    CSAfterCaptureEdit = 0,         ///< Open the editor
    CSAfterCaptureEditAndCopy = 1,  ///< Open the editor, image is already on the clipboard
    CSAfterCaptureCopy = 2,         ///< Clipboard only, no window
    CSAfterCaptureSave = 3,         ///< File only, no window
    CSAfterCaptureCopyAndSave = 4   ///< Clipboard and file, no window
};

typedef NS_ENUM(NSInteger, CSImageFormat) {
    CSImageFormatPNG = 0,
    CSImageFormatJPEG = 1,
    CSImageFormatHEIC = 2
};

typedef NS_ENUM(NSInteger, CSImageScaleMode) {
    CSImageScaleModeFull = 0,
    CSImageScaleModeStandard1x = 1,
    CSImageScaleModeMax1920 = 2,
    CSImageScaleModeMax1280 = 3
};

// General
FOUNDATION_EXPORT NSString *const CSAppearanceKey;
FOUNDATION_EXPORT NSString *const CSShowLauncherKey;
FOUNDATION_EXPORT NSString *const CSShowMenuBarIconKey;
FOUNDATION_EXPORT NSString *const CSShowDockIconKey;

// Library & Clipboard History
FOUNDATION_EXPORT NSString *const CSLibraryRetentionDaysKey;
FOUNDATION_EXPORT NSString *const CSClipboardEnabledKey;
FOUNDATION_EXPORT NSString *const CSClipboardRetentionMinutesKey;
FOUNDATION_EXPORT NSString *const CSClipboardMaxItemsKey;
FOUNDATION_EXPORT NSString *const CSClipboardImagesOnlyKey;

// Capture
FOUNDATION_EXPORT NSString *const CSAfterCaptureKey;
FOUNDATION_EXPORT NSString *const CSCloseAfterCopyKey;
FOUNDATION_EXPORT NSString *const CSKeepOnTopKey;
FOUNDATION_EXPORT NSString *const CSShowThumbnailKey;
FOUNDATION_EXPORT NSString *const CSAskWhereToSaveKey;
FOUNDATION_EXPORT NSString *const CSSaveFolderKey;
FOUNDATION_EXPORT NSString *const CSImageFormatKey;
FOUNDATION_EXPORT NSString *const CSImageQualityKey;
FOUNDATION_EXPORT NSString *const CSImageScaleModeKey;
FOUNDATION_EXPORT NSString *const CSImageOptimizeKey;
FOUNDATION_EXPORT NSString *const CSPlaySoundKey;
FOUNDATION_EXPORT NSString *const CSDelaySecondsKey;
FOUNDATION_EXPORT NSString *const CSLastAreaKey;

// Video
FOUNDATION_EXPORT NSString *const CSRecordMicrophoneKey;
FOUNDATION_EXPORT NSString *const CSRecordSystemAudioKey;
FOUNDATION_EXPORT NSString *const CSVideoCountdownKey;
FOUNDATION_EXPORT NSString *const CSVideoFPSKey;
FOUNDATION_EXPORT NSString *const CSVideoHEVCKey;
FOUNDATION_EXPORT NSString *const CSVideoMotionBlurKey;
FOUNDATION_EXPORT NSString *const CSVideoRecordCursorKey;
FOUNDATION_EXPORT NSString *const CSVideoCursorMotionBlurKey;
FOUNDATION_EXPORT NSString *const CSRecordCameraKey;
FOUNDATION_EXPORT NSString *const CSCameraDeviceIDKey;
FOUNDATION_EXPORT NSString *const CSMicrophoneDeviceIDKey;
FOUNDATION_EXPORT NSString *const CSFaceCamSizeKey;
FOUNDATION_EXPORT NSString *const CSFaceCamShapeKey;
FOUNDATION_EXPORT NSString *const CSFaceCamBorderKey;
FOUNDATION_EXPORT NSString *const CSFaceCamMirroredKey;
FOUNDATION_EXPORT NSString *const CSFaceCamZoomKey;
FOUNDATION_EXPORT NSString *const CSFaceCamPositionKey;

// Creator / Full-frame Face Cam
FOUNDATION_EXPORT NSString *const CSCreatorFaceCamMicKey;
FOUNDATION_EXPORT NSString *const CSCreatorFaceCamResolutionKey;
FOUNDATION_EXPORT NSString *const CSCreatorFaceCamPreviewKey;

// OCR / Text Selector
FOUNDATION_EXPORT NSString *const CSOCRFormatModeKey;
FOUNDATION_EXPORT NSString *const CSOCRAutoCopyKey;
FOUNDATION_EXPORT NSString *const CSOCRCloseAfterCopyKey;

/// Typed access to the settings, with every default in one place.
@interface CSPrefs : NSObject

+ (BOOL)boolForKey:(NSString *)key;
+ (NSInteger)integerForKey:(NSString *)key;
+ (double)doubleForKey:(NSString *)key;
+ (nullable NSString *)stringForKey:(NSString *)key;
+ (void)setBool:(BOOL)value forKey:(NSString *)key;
+ (void)setInteger:(NSInteger)value forKey:(NSString *)key;
+ (void)setDouble:(double)value forKey:(NSString *)key;
+ (void)setString:(nullable NSString *)value forKey:(NSString *)key;

/// The chosen save folder, or the Desktop if none is set or it no longer exists.
+ (NSURL *)saveFolder;
+ (void)setSaveFolder:(NSURL *)url;

/// A free path in the save folder, e.g. "Choxieshoot 2026-12-26 at 19.04.11.png".
+ (NSURL *)newFileURLWithExtension:(NSString *)extension;
+ (NSString *)newFileNameWithExtension:(NSString *)extension;
+ (NSString *)imageExtension;
/// Lossy compression quality in [0.10, 1.00]. Defaults to 0.85 (85%).
+ (double)imageQuality;

@end

NS_ASSUME_NONNULL_END
