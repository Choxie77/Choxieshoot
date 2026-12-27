#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSVideoMotionBlurMode) {
    CSVideoMotionBlurModeOff = 0,
    CSVideoMotionBlurModeSubtle = 1,
    CSVideoMotionBlurModeCinematic = 2,
    CSVideoMotionBlurModeHeavy = 3
};

typedef void (^VideoRecorderCompletionBlock)(NSURL * _Nullable outputURL, NSError * _Nullable error);

@interface CSRecordingOptions : NSObject
@property (nonatomic) BOOL microphone;
@property (nonatomic, copy, nullable) NSString *microphoneDeviceID;
@property (nonatomic) BOOL systemAudio;          ///< macOS 13 and later
@property (nonatomic) BOOL faceCam;
@property (nonatomic) CGWindowID faceCamWindowID;
@property (nonatomic) NSInteger framesPerSecond; ///< 30 or 60
@property (nonatomic) BOOL showsCursor;
@property (nonatomic) BOOL usesHEVC;
@property (nonatomic) CSVideoMotionBlurMode motionBlur;
+ (instancetype)optionsFromPreferences;
@end

/// Records part of the screen, and optionally the microphone and system sound, to an MP4 in the temporary folder.
/// Uses ScreenCaptureKit where available. The app's own windows are never recorded.
@interface VideoRecorder : NSObject

- (instancetype)initWithScreenRect:(NSRect)screenRect options:(CSRecordingOptions *)options;

@property (nonatomic, readonly) NSRect screenRect;
@property (nonatomic, strong, readonly) CSRecordingOptions *options;
@property (atomic, readonly) BOOL isRecording;
@property (atomic, readonly) BOOL isPaused;
@property (nonatomic, readonly, nullable) NSURL *outputURL;

/// macOS ended the capture, for example because a display was unplugged. Call stop to keep what was recorded.
@property (atomic, copy, nullable) void (^onInterrupted)(void);

+ (void)requestMicrophoneAccessIfNeeded:(void (^)(BOOL granted))completion;

- (BOOL)startRecordingWithError:(NSError * _Nullable * _Nullable)error;
- (void)pauseRecording;
- (void)resumeRecording;
- (void)stopRecordingWithCompletion:(VideoRecorderCompletionBlock)completion;
/// Stops and deletes the file.
- (void)cancelRecording;
/// Updates which face cam bubble window is excepted from own-app exclusion (0 hides it).
- (void)updateFaceCamWindowID:(CGWindowID)windowID;

@end

NS_ASSUME_NONNULL_END
