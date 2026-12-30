#import "FaceCamRecorder.h"
#import "CSControls.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

@implementation CSFaceCamRecordingOptions

+ (instancetype)optionsFromPreferences {
    CSFaceCamRecordingOptions *options = [[self alloc] init];
    options.cameraDeviceID = [CSPrefs stringForKey:CSCameraDeviceIDKey];
    options.microphone = [CSPrefs boolForKey:CSCreatorFaceCamMicKey];
    options.microphoneDeviceID = [CSPrefs stringForKey:CSMicrophoneDeviceIDKey];
    NSInteger res = [CSPrefs integerForKey:CSCreatorFaceCamResolutionKey];
    options.resolution = (CSFaceCamResolution)MIN(MAX(res, CSFaceCamResolution720p), CSFaceCamResolutionBest);
    options.usesHEVC = [CSPrefs boolForKey:CSVideoHEVCKey];
    options.showPreview = [CSPrefs boolForKey:CSCreatorFaceCamPreviewKey];
    options.mirroredPreview = [CSPrefs boolForKey:CSFaceCamMirroredKey];
    return options;
}

@end

#pragma mark - Compact Floating Preview Panel

@interface CSFaceCamPreviewPanel : NSPanel
@property (nonatomic, strong, readonly) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic, copy, nullable) void (^onStopClicked)(void);
- (void)setMirrored:(BOOL)mirrored;
- (void)setElapsedText:(NSString *)text paused:(BOOL)paused;
@end

@implementation CSFaceCamPreviewPanel {
    AVCaptureVideoPreviewLayer *_previewLayer;
    NSView *_videoHost;
    NSTextField *_clockLabel;
    NSView *_recDot;
    CSButton *_stopButton;
}

- (instancetype)init {
    CGFloat w = 240.0;
    CGFloat h = 152.0;
    NSScreen *screen = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);
    NSRect frame = NSMakeRect(floor(NSMaxX(vis) - w - 20.0), floor(NSMinY(vis) + 20.0), w, h);

    self = [super initWithContentRect:frame
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.level = NSFloatingWindowLevel;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.becomesKeyOnlyIfNeeded = YES;
    self.movableByWindowBackground = YES;
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.sharingType = NSWindowSharingNone;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorIgnoresCycle;

    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    root.wantsLayer = YES;
    root.layer.cornerRadius = 12.0;
    root.layer.masksToBounds = YES;
    root.layer.borderWidth = 1.0;
    root.layer.backgroundColor = [CSTheme hudSurface].CGColor;
    root.layer.borderColor = [CSTheme hudBorder].CGColor;
    self.contentView = root;

    _videoHost = [[NSView alloc] initWithFrame:NSMakeRect(0, 28.0, w, h - 28.0)];
    _videoHost.wantsLayer = YES;
    _videoHost.layer.backgroundColor = [NSColor blackColor].CGColor;
    _videoHost.layer.masksToBounds = YES;
    [root addSubview:_videoHost];

    _previewLayer = [[AVCaptureVideoPreviewLayer alloc] init];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _previewLayer.frame = _videoHost.bounds;
    _previewLayer.anchorPoint = CGPointMake(0.5, 0.5);
    _previewLayer.position = CGPointMake(NSMidX(_videoHost.bounds), NSMidY(_videoHost.bounds));
    [_videoHost.layer addSublayer:_previewLayer];

    NSView *bar = [CSControls fillViewWithFrame:NSMakeRect(0, 0, w, 28.0) color:[CSTheme hudSurface]];
    [root addSubview:bar];

    _recDot = [CSControls fillViewWithFrame:NSMakeRect(10.0, 10.0, 8.0, 8.0) color:[CSTheme videoAccent]];
    _recDot.layer.cornerRadius = 4.0;
    [bar addSubview:_recDot];

    _clockLabel = [CSControls labelWithString:@"0:00" size:11.5 weight:NSFontWeightSemibold color:[NSColor whiteColor]];
    _clockLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.5 weight:NSFontWeightSemibold];
    _clockLabel.frame = NSMakeRect(24.0, 6.0, 64.0, 16.0);
    [bar addSubview:_clockLabel];

    NSTextField *badge = [CSControls labelWithString:@"CAM" size:10.0 weight:NSFontWeightSemibold color:[CSTheme mutedText]];
    badge.frame = NSMakeRect(92.0, 7.0, 36.0, 14.0);
    [bar addSubview:badge];

    _stopButton = [CSButton buttonWithTitle:@"Stop" symbol:@"stop.fill" kind:CSButtonKindPrimary target:self action:@selector(stopClicked:)];
    _stopButton.accentColor = [CSTheme videoAccent];
    _stopButton.onAccentColor = [CSTheme onVideoAccent];
    _stopButton.symbolSize = 9.0;
    _stopButton.frame = NSMakeRect(w - 64.0, 3.0, 56.0, 22.0);
    [bar addSubview:_stopButton];

    return self;
}

- (AVCaptureVideoPreviewLayer *)previewLayer { return _previewLayer; }

- (void)setMirrored:(BOOL)mirrored {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _previewLayer.transform = CATransform3DMakeScale(mirrored ? -1.0 : 1.0, 1.0, 1.0);
    [CATransaction commit];
}

- (void)setElapsedText:(NSString *)text paused:(BOOL)paused {
    _clockLabel.stringValue = text ?: @"0:00";
    _recDot.layer.backgroundColor = (paused ? [CSTheme warning] : [CSTheme videoAccent]).CGColor;
}

- (void)stopClicked:(id)sender {
    if (self.onStopClicked != nil) {
        self.onStopClicked();
    }
}

@end

#pragma mark - FaceCamRecorder

@interface FaceCamRecorder () <AVCaptureFileOutputRecordingDelegate>
@property (atomic, readwrite) BOOL isRecording;
@property (atomic, readwrite) BOOL isPaused;
@property (nonatomic, readwrite, nullable) NSURL *outputURL;
@end

@implementation FaceCamRecorder {
    dispatch_queue_t _queue;
    AVCaptureSession *_session;
    AVCaptureMovieFileOutput *_movieOutput;
    CSFaceCamPreviewPanel *_previewPanel;
    id _runtimeErrorObserver;
    NSTimer *_tickTimer;
    CFTimeInterval _started;
    CFTimeInterval _pauseStarted;
    CFTimeInterval _pausedTotal;
    FaceCamRecorderCompletionBlock _stopCompletion;
    BOOL _cancelled;
    BOOL _testMode;
}

- (instancetype)initWithOptions:(CSFaceCamRecordingOptions *)options {
    if ((self = [super init])) {
        _options = options ?: [CSFaceCamRecordingOptions optionsFromPreferences];
        _queue = dispatch_queue_create("com.choxieshoot.facecamrecorder", DISPATCH_QUEUE_SERIAL);
        _testMode = getenv("CS_TEST_MODE") != NULL;
        NSString *name = [NSString stringWithFormat:@"Choxieshoot-FaceCam-%@.mov", [NSUUID UUID].UUIDString];
        _outputURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    }
    return self;
}

- (nullable AVCaptureDevice *)resolveCamera {
    NSString *uid = self.options.cameraDeviceID;
    if (uid.length > 0) {
        AVCaptureDevice *device = [AVCaptureDevice deviceWithUniqueID:uid];
        if (device != nil && [device hasMediaType:AVMediaTypeVideo]) {
            return device;
        }
    }
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
}

- (nullable AVCaptureDevice *)resolveMicrophone {
    NSString *uid = self.options.microphoneDeviceID;
    if (uid.length > 0) {
        AVCaptureDevice *device = [AVCaptureDevice deviceWithUniqueID:uid];
        if (device != nil && [device hasMediaType:AVMediaTypeAudio]) {
            return device;
        }
    }
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
}

- (AVCaptureSessionPreset)preferredPresetForSession:(AVCaptureSession *)session {
    switch (self.options.resolution) {
        case CSFaceCamResolution720p:
            if ([session canSetSessionPreset:AVCaptureSessionPreset1280x720]) {
                return AVCaptureSessionPreset1280x720;
            }
            break;
        case CSFaceCamResolution1080p:
            if ([session canSetSessionPreset:AVCaptureSessionPreset1920x1080]) {
                return AVCaptureSessionPreset1920x1080;
            }
            if ([session canSetSessionPreset:AVCaptureSessionPreset1280x720]) {
                return AVCaptureSessionPreset1280x720;
            }
            break;
        case CSFaceCamResolutionBest:
            if ([session canSetSessionPreset:AVCaptureSessionPresetHigh]) {
                return AVCaptureSessionPresetHigh;
            }
            break;
    }
    return [session canSetSessionPreset:AVCaptureSessionPresetHigh] ? AVCaptureSessionPresetHigh : AVCaptureSessionPresetMedium;
}

- (void)startClockTimer {
    [self stopClockTimer];
    _started = CACurrentMediaTime();
    _pausedTotal = 0.0;
    _pauseStarted = 0.0;
    __weak typeof(self) weakSelf = self;
    _tickTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self.isRecording) {
            return;
        }
        CFTimeInterval elapsed = self.isPaused
            ? (self->_pauseStarted - self->_started - self->_pausedTotal)
            : (CACurrentMediaTime() - self->_started - self->_pausedTotal);
        NSInteger secs = MAX(0, (NSInteger)floor(elapsed));
        NSString *clock = [NSString stringWithFormat:@"%ld:%02ld", (long)(secs / 60), (long)(secs % 60)];
        [self->_previewPanel setElapsedText:clock paused:self.isPaused];
        if (self.onTick != nil) {
            self.onTick(clock);
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:_tickTimer forMode:NSRunLoopCommonModes];
}

- (void)stopClockTimer {
    [_tickTimer invalidate];
    _tickTimer = nil;
}

- (BOOL)startRecordingWithError:(NSError * _Nullable * _Nullable)error {
    if (self.isRecording) {
        return YES;
    }
    if (_testMode) {
        self.isRecording = YES;
        self.isPaused = NO;
        _cancelled = NO;
        [self startClockTimer];
        return YES;
    }

    AVCaptureDevice *camera = [self resolveCamera];
    if (camera == nil) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"Choxieshoot.FaceCamRecorder" code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"No camera was found. Connect a webcam and try again."}];
        }
        return NO;
    }

    AVCaptureSession *session = [[AVCaptureSession alloc] init];
    session.sessionPreset = [self preferredPresetForSession:session];

    NSError *inputError = nil;
    AVCaptureDeviceInput *videoInput = [AVCaptureDeviceInput deviceInputWithDevice:camera error:&inputError];
    if (videoInput == nil || ![session canAddInput:videoInput]) {
        if (error != NULL) {
            *error = inputError ?: [NSError errorWithDomain:@"Choxieshoot.FaceCamRecorder" code:2
                                                   userInfo:@{NSLocalizedDescriptionKey: @"Could not open the selected camera."}];
        }
        return NO;
    }
    [session addInput:videoInput];

    if (self.options.microphone) {
        AVCaptureDevice *mic = [self resolveMicrophone];
        if (mic != nil) {
            AVCaptureDeviceInput *audioInput = [AVCaptureDeviceInput deviceInputWithDevice:mic error:nil];
            if (audioInput != nil && [session canAddInput:audioInput]) {
                [session addInput:audioInput];
            }
        }
    }

    AVCaptureMovieFileOutput *movieOutput = [[AVCaptureMovieFileOutput alloc] init];
    if (![session canAddOutput:movieOutput]) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"Choxieshoot.FaceCamRecorder" code:3
                                     userInfo:@{NSLocalizedDescriptionKey: @"Could not configure movie recording output."}];
        }
        return NO;
    }
    [session addOutput:movieOutput];

    AVCaptureConnection *videoConnection = [movieOutput connectionWithMediaType:AVMediaTypeVideo];
    if (videoConnection != nil) {
        AVVideoCodecType codec = self.options.usesHEVC ? AVVideoCodecTypeHEVC : AVVideoCodecTypeH264;
        [movieOutput setOutputSettings:@{AVVideoCodecKey: codec} forConnection:videoConnection];
    }

    _session = session;
    _movieOutput = movieOutput;
    _cancelled = NO;
    self.isRecording = YES;
    self.isPaused = NO;

    __weak typeof(self) weakSelf = self;
    _runtimeErrorObserver = [[NSNotificationCenter defaultCenter] addObserverForName:AVCaptureSessionRuntimeErrorNotification
                                                                                object:session
                                                                                 queue:[NSOperationQueue mainQueue]
                                                                            usingBlock:^(NSNotification *note) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self != nil && self.isRecording && self.onInterrupted != nil) {
            self.onInterrupted();
        }
    }];

    if (self.options.showPreview) {
        CSFaceCamPreviewPanel *panel = [[CSFaceCamPreviewPanel alloc] init];
        panel.previewLayer.session = session;
        [panel setMirrored:self.options.mirroredPreview];
        panel.onStopClicked = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil && self.onRequestStop != nil) {
                self.onRequestStop();
            }
        };
        _previewPanel = panel;
        [panel orderFrontRegardless];
    }

    [self startClockTimer];

    NSURL *outputURL = self.outputURL;
    dispatch_async(_queue, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_cancelled) {
            return;
        }
        [session startRunning];
        if (!self->_cancelled && !movieOutput.isRecording) {
            [movieOutput startRecordingToOutputFileURL:outputURL recordingDelegate:self];
        }
    });
    return YES;
}

- (void)pauseRecording {
    if (!self.isRecording || self.isPaused) {
        return;
    }
    self.isPaused = YES;
    _pauseStarted = CACurrentMediaTime();
    if (!_testMode && _movieOutput.isRecording) {
        [_movieOutput pauseRecording];
    }
}

- (void)resumeRecording {
    if (!self.isRecording || !self.isPaused) {
        return;
    }
    self.isPaused = NO;
    _pausedTotal += CACurrentMediaTime() - _pauseStarted;
    if (!_testMode && _movieOutput.isRecordingPaused) {
        [_movieOutput resumeRecording];
    }
}

- (void)teardownUIAndObservers {
    [self stopClockTimer];
    if (_runtimeErrorObserver != nil) {
        [[NSNotificationCenter defaultCenter] removeObserver:_runtimeErrorObserver];
        _runtimeErrorObserver = nil;
    }
    if (_previewPanel != nil) {
        _previewPanel.previewLayer.session = nil;
        [_previewPanel close];
        _previewPanel = nil;
    }
}

- (void)stopRecordingWithCompletion:(FaceCamRecorderCompletionBlock)completion {
    if (!self.isRecording) {
        if (completion != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil); });
        }
        return;
    }
    self.isRecording = NO;
    self.isPaused = NO;
    [self teardownUIAndObservers];

    if (_testMode) {
        NSURL *url = _cancelled ? nil : self.outputURL;
        if (completion != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(url, nil); });
        }
        return;
    }

    _stopCompletion = [completion copy];
    AVCaptureMovieFileOutput *movieOutput = _movieOutput;
    AVCaptureSession *session = _session;
    dispatch_async(_queue, ^{
        if (movieOutput != nil && movieOutput.isRecording) {
            [movieOutput stopRecording];
        } else {
            if (session != nil && session.isRunning) {
                [session stopRunning];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                FaceCamRecorderCompletionBlock cb = self->_stopCompletion;
                self->_stopCompletion = nil;
                self->_session = nil;
                self->_movieOutput = nil;
                if (cb != nil) {
                    cb(nil, nil);
                }
            });
        }
    });
}

- (void)cancelRecording {
    _cancelled = YES;
    self.isRecording = NO;
    self.isPaused = NO;
    _stopCompletion = nil;
    [self teardownUIAndObservers];

    NSURL *url = self.outputURL;
    if (_testMode) {
        if (url != nil) {
            [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
        }
        return;
    }

    AVCaptureMovieFileOutput *movieOutput = _movieOutput;
    AVCaptureSession *session = _session;
    _movieOutput = nil;
    _session = nil;
    dispatch_async(_queue, ^{
        if (movieOutput != nil && movieOutput.isRecording) {
            [movieOutput stopRecording];
        }
        if (session != nil && session.isRunning) {
            [session stopRunning];
        }
        if (url != nil) {
            [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
        }
    });
}

#pragma mark - AVCaptureFileOutputRecordingDelegate

- (void)captureOutput:(AVCaptureFileOutput *)output
didFinishRecordingToOutputFileAtURL:(NSURL *)outputFileURL
      fromConnections:(NSArray<AVCaptureConnection *> *)connections
                error:(nullable NSError *)error {
    AVCaptureSession *session = _session;
    _session = nil;
    _movieOutput = nil;
    dispatch_async(_queue, ^{
        if (session != nil && session.isRunning) {
            [session stopRunning];
        }
    });

    if (_cancelled) {
        [[NSFileManager defaultManager] removeItemAtURL:outputFileURL error:nil];
        return;
    }

    // AVFoundation may report an error even when a usable file was written (e.g. disk full / stopped early).
    BOOL savedSuccessfully = [error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] boolValue];
    BOOL hasFile = [[NSFileManager defaultManager] fileExistsAtPath:outputFileURL.path];
    NSURL *finalURL = (error == nil || (savedSuccessfully && hasFile)) ? outputFileURL : nil;
    NSError *finalError = finalURL != nil ? nil : error;

    dispatch_async(dispatch_get_main_queue(), ^{
        FaceCamRecorderCompletionBlock cb = self->_stopCompletion;
        self->_stopCompletion = nil;
        if (cb != nil) {
            cb(finalURL, finalError);
        }
    });
}

- (void)dealloc {
    [self teardownUIAndObservers];
    if (_session != nil && _session.isRunning) {
        [_session stopRunning];
    }
}

@end
