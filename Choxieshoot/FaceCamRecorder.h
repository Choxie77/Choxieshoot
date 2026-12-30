#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSFaceCamResolution) {
    CSFaceCamResolution720p = 0,
    CSFaceCamResolution1080p = 1,
    CSFaceCamResolutionBest = 2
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

/// Centered dark frosted countdown overlay (3, 2, 1) with pulsing coral ring.
@interface CSFaceCamCountdownOverlay : NSPanel
- (instancetype)initWithScreen:(nullable NSScreen *)screen;
- (void)startFrom:(NSInteger)seconds
           onTick:(void (^ _Nullable)(NSInteger remaining))onTick
       completion:(dispatch_block_t)completion
         onCancel:(dispatch_block_t)onCancel;
- (void)dismiss;
@end

/// Ultra-lightweight standalone full-frame camera recorder backed directly by AVCaptureSession +
/// AVCaptureMovieFileOutput. Records the camera sensor at full frame without capturing the screen,
/// so the user can keep working in any app or Space in the background.
@interface FaceCamRecorder : NSObject

- (instancetype)initWithOptions:(CSFaceCamRecordingOptions *)options;

@property (nonatomic, strong, readonly) CSFaceCamRecordingOptions *options;
@property (atomic, readonly) BOOL isRecording;
@property (atomic, readonly) BOOL isPaused;
@property (nonatomic, readonly, nullable) NSURL *outputURL;

/// Called on the main queue if macOS interrupts the capture session while recording.
@property (atomic, copy, nullable) void (^onInterrupted)(void);
/// Called on the main queue roughly once a second with formatted elapsed time (e.g. "0:12").
@property (nonatomic, copy, nullable) void (^onTick)(NSString *clock);
/// Called on the main queue when the user clicks Stop on the floating preview HUD.
@property (nonatomic, copy, nullable) void (^onRequestStop)(void);
/// Called on the main queue when the user confirms Discard on the floating preview HUD.
@property (nonatomic, copy, nullable) void (^onRequestCancel)(void);

- (BOOL)startRecordingWithError:(NSError * _Nullable * _Nullable)error;
- (void)pauseRecording;
- (void)resumeRecording;
- (void)stopRecordingWithCompletion:(FaceCamRecorderCompletionBlock)completion;
/// Stops recording immediately and deletes the temporary file.
- (void)cancelRecording;

@end

NS_ASSUME_NONNULL_END
