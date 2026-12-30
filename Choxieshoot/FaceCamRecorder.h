#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSFaceCamResolution) {
    CSFaceCamResolution720p = 0,
    CSFaceCamResolution1080p = 1,
    CSFaceCamResolutionBest = 2
};

typedef NS_ENUM(NSInteger, CSFaceCamState) {
    CSFaceCamStateIdle = 0,
    CSFaceCamStatePreview = 1,
    CSFaceCamStateCountdown = 2,
    CSFaceCamStateRecording = 3,
    CSFaceCamStatePaused = 4
};

typedef void (^FaceCamRecorderCompletionBlock)(NSURL * _Nullable outputURL, NSError * _Nullable error);

@interface CSFaceCamRecordingOptions : NSObject
@property (nonatomic, copy, nullable) NSString *cameraDeviceID;
@property (nonatomic) BOOL microphone;
@property (nonatomic, copy, nullable) NSString *microphoneDeviceID;
@property (nonatomic) CSFaceCamResolution resolution;
@property (nonatomic) BOOL usesHEVC;
@property (nonatomic) BOOL showPreview;
@property (nonatomic) BOOL mirroredPreview;
+ (instancetype)optionsFromPreferences;
+ (NSString *)badgeTextForResolution:(CSFaceCamResolution)resolution;
@end

/// Lightweight standalone full-frame camera studio backed directly by AVCaptureSession +
/// AVCaptureMovieFileOutput. Opens a live "get ready" preview first so the user can check framing
/// and mic before starting (with countdown right over the preview), then lets them pause, resize
/// between Studio and Corner size, stop, or discard while using the computer in the background.
@interface FaceCamRecorder : NSObject

- (instancetype)initWithOptions:(CSFaceCamRecordingOptions *)options;

@property (nonatomic, strong, readonly) CSFaceCamRecordingOptions *options;
@property (atomic, readonly) CSFaceCamState state;
@property (atomic, readonly) BOOL isRecording;
@property (atomic, readonly) BOOL isPaused;
@property (nonatomic, readonly, nullable) NSURL *outputURL;

/// Called on the main queue if macOS interrupts the capture session while recording.
@property (atomic, copy, nullable) void (^onInterrupted)(void);
/// Called on the main queue with formatted elapsed time or countdown ("in 3", "0:12").
@property (nonatomic, copy, nullable) void (^onTick)(NSString *clock);
/// Called on the main queue when recording state changes (for menu bar updates).
@property (nonatomic, copy, nullable) void (^onStateChanged)(CSFaceCamState state);
/// Called on the main queue when the user clicks Stop on the studio HUD.
@property (nonatomic, copy, nullable) void (^onRequestStop)(void);
/// Called on the main queue when the user cancels preview/countdown or confirms Discard.
@property (nonatomic, copy, nullable) void (^onRequestCancel)(void);

/// Opens the large live "get ready" preview window with Start Recording and Cancel controls.
- (BOOL)openPreviewWithError:(NSError * _Nullable * _Nullable)error;
/// Starts recording immediately (or runs the countdown when `countdownSeconds > 0`).
- (BOOL)startRecordingWithError:(NSError * _Nullable * _Nullable)error;
- (void)startWithCountdown:(NSInteger)seconds;
- (void)pauseRecording;
- (void)resumeRecording;
- (void)stopRecordingWithCompletion:(FaceCamRecorderCompletionBlock)completion;
/// Stops recording immediately, closes the preview, and deletes the temporary file.
- (void)cancelRecording;

@end

NS_ASSUME_NONNULL_END
