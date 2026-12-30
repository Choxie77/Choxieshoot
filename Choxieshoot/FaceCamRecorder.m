#import "FaceCamRecorder.h"
#import "CSControls.h"
#import "CSHoverTooltip.h"
#import "CSNotice.h"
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

+ (NSString *)badgeTextForResolution:(CSFaceCamResolution)resolution {
    switch (resolution) {
        case CSFaceCamResolution720p: return @"720p";
        case CSFaceCamResolution1080p: return @"1080p";
        case CSFaceCamResolutionBest: return @"MAX";
    }
}

@end

#pragma mark - Centered Countdown Overlay

@implementation CSFaceCamCountdownOverlay {
    NSView *_disc;
    NSTextField *_numberLabel;
    NSTextField *_captionLabel;
    NSTimer *_timer;
    id _keyMonitor;
    dispatch_block_t _onCancel;
    BOOL _dismissed;
}

- (instancetype)initWithScreen:(nullable NSScreen *)screen {
    NSScreen *target = screen ?: ([NSScreen mainScreen] ?: [NSScreen screens].firstObject);
    NSRect vis = target != nil ? target.frame : NSMakeRect(0, 0, 1280, 800);
    CGFloat size = 144.0;
    NSRect frame = NSMakeRect(floor(NSMidX(vis) - size / 2.0), floor(NSMidY(vis) - size / 2.0), size, size);

    self = [super initWithContentRect:frame
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.level = NSPopUpMenuWindowLevel;
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.sharingType = NSWindowSharingNone;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorIgnoresCycle;

    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, size, size)];
    root.wantsLayer = YES;
    self.contentView = root;

    _disc = [[NSView alloc] initWithFrame:root.bounds];
    _disc.wantsLayer = YES;
    _disc.layer.cornerRadius = size / 2.0;
    _disc.layer.backgroundColor = [[CSTheme hudSurface] colorWithAlphaComponent:0.92].CGColor;
    _disc.layer.borderWidth = 2.5;
    _disc.layer.borderColor = [CSTheme videoAccent].CGColor;
    [root addSubview:_disc];

    _numberLabel = [CSControls labelWithString:@"3" size:58.0 weight:NSFontWeightBold color:[NSColor whiteColor]];
    _numberLabel.font = [NSFont monospacedDigitSystemFontOfSize:58.0 weight:NSFontWeightBold];
    _numberLabel.alignment = NSTextAlignmentCenter;
    _numberLabel.frame = NSMakeRect(0, 44.0, size, 66.0);
    [_disc addSubview:_numberLabel];

    _captionLabel = [CSControls labelWithString:@"CAMERA · ESC TO CANCEL" size:8.5 weight:NSFontWeightSemibold color:[CSTheme mutedText]];
    _captionLabel.alignment = NSTextAlignmentCenter;
    _captionLabel.frame = NSMakeRect(8.0, 26.0, size - 16.0, 14.0);
    [_disc addSubview:_captionLabel];

    return self;
}

- (void)pulseNumber:(NSInteger)num {
    _numberLabel.stringValue = [NSString stringWithFormat:@"%ld", (long)num];
    CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    scale.fromValue = @(1.14);
    scale.toValue = @(1.0);
    scale.duration = 0.28;
    scale.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    _disc.layer.anchorPoint = CGPointMake(0.5, 0.5);
    _disc.layer.position = CGPointMake(NSMidX(self.contentView.bounds), NSMidY(self.contentView.bounds));
    [_disc.layer addAnimation:scale forKey:@"pulse"];
}

- (void)startFrom:(NSInteger)seconds
           onTick:(void (^ _Nullable)(NSInteger remaining))onTick
       completion:(dispatch_block_t)completion
         onCancel:(dispatch_block_t)onCancel {
    _onCancel = [onCancel copy];
    _dismissed = NO;
    [self orderFrontRegardless];

    if (_keyMonitor == nil) {
        __weak typeof(self) weakSelf = self;
        _keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
            if (event.keyCode == 53) { // Escape
                __strong typeof(weakSelf) self = weakSelf;
                if (self != nil && !self->_dismissed) {
                    dispatch_block_t cancel = self->_onCancel;
                    [self dismiss];
                    if (cancel != nil) { cancel(); }
                    return nil;
                }
            }
            return event;
        }];
    }

    __block NSInteger remaining = MAX(1, seconds);
    [self pulseNumber:remaining];
    if (onTick != nil) { onTick(remaining); }

    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_dismissed) {
            [timer invalidate];
            return;
        }
        remaining--;
        if (remaining > 0) {
            [self pulseNumber:remaining];
            if (onTick != nil) { onTick(remaining); }
        } else {
            [timer invalidate];
            self->_timer = nil;
            [self dismiss];
            if (completion != nil) { completion(); }
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)mouseDown:(NSEvent *)event {
    dispatch_block_t cancel = _onCancel;
    [self dismiss];
    if (cancel != nil) { cancel(); }
}

- (void)dismiss {
    _dismissed = YES;
    [_timer invalidate];
    _timer = nil;
    if (_keyMonitor != nil) {
        [NSEvent removeMonitor:_keyMonitor];
        _keyMonitor = nil;
    }
    _onCancel = nil;
    [self close];
}

- (void)dealloc {
    [_timer invalidate];
    if (_keyMonitor != nil) {
        [NSEvent removeMonitor:_keyMonitor];
    }
}

@end

#pragma mark - Studio Floating Preview HUD

@interface CSFaceCamPreviewPanel : NSPanel
@property (nonatomic, strong, readonly) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic, copy, nullable) dispatch_block_t onToggleMirror;
@property (nonatomic, copy, nullable) dispatch_block_t onHidePreview;
@property (nonatomic, copy, nullable) dispatch_block_t onTogglePause;
@property (nonatomic, copy, nullable) dispatch_block_t onStopClicked;
@property (nonatomic, copy, nullable) dispatch_block_t onDiscardClicked;
- (void)setMirrored:(BOOL)mirrored;
- (void)setResolutionBadge:(NSString *)badge;
- (void)setElapsedText:(NSString *)text paused:(BOOL)paused;
@end

@implementation CSFaceCamPreviewPanel {
    AVCaptureVideoPreviewLayer *_previewLayer;
    NSView *_videoHost;
    NSView *_recDot;
    NSTextField *_stateLabel;
    NSTextField *_clockLabel;
    NSTextField *_resBadge;
    CSButton *_mirrorButton;
    CSButton *_hideButton;
    CSButton *_pauseButton;
    CSButton *_stopButton;
    CSButton *_discardButton;
    BOOL _mirrored;
    BOOL _armedToDiscard;
}

- (instancetype)init {
    CGFloat w = 320.0;
    CGFloat barH = 44.0;
    CGFloat videoH = 180.0;
    CGFloat h = videoH + barH;
    NSScreen *screen = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);
    NSRect frame = NSMakeRect(floor(NSMaxX(vis) - w - 22.0), floor(NSMinY(vis) + 22.0), w, h);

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
    root.layer.cornerRadius = 14.0;
    root.layer.masksToBounds = YES;
    root.layer.borderWidth = 1.0;
    root.layer.backgroundColor = [CSTheme hudSurface].CGColor;
    root.layer.borderColor = [CSTheme hudBorder].CGColor;
    self.contentView = root;

    // Video surface
    _videoHost = [[NSView alloc] initWithFrame:NSMakeRect(0, barH, w, videoH)];
    _videoHost.wantsLayer = YES;
    _videoHost.layer.backgroundColor = [NSColor colorWithWhite:0.06 alpha:1.0].CGColor;
    _videoHost.layer.masksToBounds = YES;
    [root addSubview:_videoHost];

    _previewLayer = [[AVCaptureVideoPreviewLayer alloc] init];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _previewLayer.frame = _videoHost.bounds;
    _previewLayer.anchorPoint = CGPointMake(0.5, 0.5);
    _previewLayer.position = CGPointMake(NSMidX(_videoHost.bounds), NSMidY(_videoHost.bounds));
    [_videoHost.layer addSublayer:_previewLayer];

    // Top-left floating status pill (REC dot + clock)
    NSView *statusPill = [[NSView alloc] initWithFrame:NSMakeRect(10.0, videoH - 32.0, 108.0, 22.0)];
    statusPill.wantsLayer = YES;
    statusPill.layer.cornerRadius = 11.0;
    statusPill.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.58].CGColor;
    [_videoHost addSubview:statusPill];

    _recDot = [CSControls fillViewWithFrame:NSMakeRect(8.0, 7.0, 8.0, 8.0) color:[CSTheme videoAccent]];
    _recDot.layer.cornerRadius = 4.0;
    [statusPill addSubview:_recDot];

    _stateLabel = [CSControls labelWithString:@"REC" size:9.5 weight:NSFontWeightBold color:[NSColor whiteColor]];
    _stateLabel.frame = NSMakeRect(20.0, 4.0, 32.0, 13.0);
    [statusPill addSubview:_stateLabel];

    _clockLabel = [CSControls labelWithString:@"0:00" size:11.0 weight:NSFontWeightSemibold color:[NSColor whiteColor]];
    _clockLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.0 weight:NSFontWeightSemibold];
    _clockLabel.alignment = NSTextAlignmentRight;
    _clockLabel.frame = NSMakeRect(50.0, 3.5, 48.0, 15.0);
    [statusPill addSubview:_clockLabel];

    // Top-right floating resolution badge
    NSView *resPill = [[NSView alloc] initWithFrame:NSMakeRect(w - 58.0, videoH - 32.0, 48.0, 22.0)];
    resPill.wantsLayer = YES;
    resPill.layer.cornerRadius = 11.0;
    resPill.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.58].CGColor;
    [_videoHost addSubview:resPill];

    _resBadge = [CSControls labelWithString:@"1080p" size:9.5 weight:NSFontWeightSemibold color:[NSColor colorWithWhite:1.0 alpha:0.9]];
    _resBadge.alignment = NSTextAlignmentCenter;
    _resBadge.frame = NSMakeRect(0, 4.0, 48.0, 14.0);
    [resPill addSubview:_resBadge];

    // Control bar hairline + buttons
    NSView *bar = [CSControls fillViewWithFrame:NSMakeRect(0, 0, w, barH) color:[CSTheme hudSurface]];
    [root addSubview:bar];
    [bar addSubview:[CSControls fillViewWithFrame:NSMakeRect(0, barH - 1.0, w, 1.0) color:[CSTheme hudBorder]]];

    NSColor *coral = [CSTheme videoAccent];
    NSColor *onCoral = [CSTheme onVideoAccent];

    _mirrorButton = [self makeHudButton:nil symbol:@"arrow.left.and.right" kind:CSButtonKindPlain action:@selector(mirrorClicked:) width:30.0 coral:coral onCoral:onCoral];
    _hideButton = [self makeHudButton:nil symbol:@"eye.slash" kind:CSButtonKindPlain action:@selector(hideClicked:) width:30.0 coral:coral onCoral:onCoral];
    _pauseButton = [self makeHudButton:@"Pause" symbol:@"pause.fill" kind:CSButtonKindPlain action:@selector(pauseClicked:) width:80.0 coral:coral onCoral:onCoral];
    _stopButton = [self makeHudButton:@"Stop" symbol:@"stop.fill" kind:CSButtonKindPrimary action:@selector(stopClicked:) width:74.0 coral:coral onCoral:onCoral];
    _discardButton = [self makeHudButton:nil symbol:@"trash" kind:CSButtonKindGhost action:@selector(discardClicked:) width:30.0 coral:coral onCoral:onCoral];

    CGFloat x = 10.0;
    _mirrorButton.frame = NSMakeRect(x, 8.0, 30.0, 28.0); x += 36.0;
    _hideButton.frame = NSMakeRect(x, 8.0, 30.0, 28.0); x += 36.0;
    [bar addSubview:[CSControls fillViewWithFrame:NSMakeRect(x + 2.0, 12.0, 1.0, 20.0) color:[CSTheme hudBorder]]];
    x += 12.0;
    _pauseButton.frame = NSMakeRect(x, 8.0, 80.0, 28.0); x += 86.0;
    _stopButton.frame = NSMakeRect(x, 8.0, 74.0, 28.0); x += 82.0;
    _discardButton.frame = NSMakeRect(w - 40.0, 8.0, 30.0, 28.0);

    for (NSView *b in @[_mirrorButton, _hideButton, _pauseButton, _stopButton, _discardButton]) {
        [bar addSubview:b];
    }

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:_mirrorButton title:@"Mirror preview" shortcut:nil explanation:@"Flips the live preview only; the saved video stays natural."];
    [tips registerView:_hideButton title:@"Hide preview" shortcut:nil explanation:@"Keeps recording invisibly in the background. Stop anytime from the menu bar."];
    [tips registerView:_pauseButton title:@"Pause" shortcut:nil explanation:@"Pauses recording into the same video file."];
    [tips registerView:_stopButton title:@"Stop" shortcut:nil explanation:@"Ends recording and opens it in the video editor."];
    [tips registerView:_discardButton title:@"Discard" shortcut:nil explanation:@"Throws this take away. Click twice to confirm."];

    [self startPulseAnimation];
    return self;
}

- (CSButton *)makeHudButton:(nullable NSString *)title
                     symbol:(nullable NSString *)symbol
                       kind:(CSButtonKind)kind
                     action:(SEL)action
                      width:(CGFloat)width
                      coral:(NSColor *)coral
                    onCoral:(NSColor *)onCoral {
    CSButton *btn = [CSButton buttonWithTitle:title symbol:symbol kind:kind target:self action:action];
    btn.accentColor = coral;
    btn.onAccentColor = onCoral;
    btn.symbolSize = 11.0;
    btn.frame = NSMakeRect(0, 0, width, 28.0);
    return btn;
}

- (void)startPulseAnimation {
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = @(1.0);
    pulse.toValue = @(0.35);
    pulse.duration = 0.85;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [_recDot.layer addAnimation:pulse forKey:@"recPulse"];
}

- (AVCaptureVideoPreviewLayer *)previewLayer { return _previewLayer; }

- (void)setMirrored:(BOOL)mirrored {
    _mirrored = mirrored;
    _mirrorButton.active = mirrored;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _previewLayer.transform = CATransform3DMakeScale(mirrored ? -1.0 : 1.0, 1.0, 1.0);
    [CATransaction commit];
}

- (void)setResolutionBadge:(NSString *)badge {
    _resBadge.stringValue = badge ?: @"1080p";
}

- (void)setElapsedText:(NSString *)text paused:(BOOL)paused {
    _clockLabel.stringValue = text ?: @"0:00";
    _stateLabel.stringValue = paused ? @"HOLD" : @"REC";
    _pauseButton.title = paused ? @"Resume" : @"Pause";
    _pauseButton.symbolName = paused ? @"play.fill" : @"pause.fill";
    _recDot.layer.backgroundColor = (paused ? [CSTheme warning] : [CSTheme videoAccent]).CGColor;
    if (paused) {
        [_recDot.layer removeAnimationForKey:@"recPulse"];
        _recDot.layer.opacity = 1.0;
    } else if ([_recDot.layer animationForKey:@"recPulse"] == nil) {
        [self startPulseAnimation];
    }
}

- (void)mirrorClicked:(id)sender {
    [self setMirrored:!_mirrored];
    [CSPrefs setBool:_mirrored forKey:CSFaceCamMirroredKey];
    if (self.onToggleMirror != nil) {
        self.onToggleMirror();
    }
}

- (void)hideClicked:(id)sender {
    [self orderOut:nil];
    [CSNotice showMessage:@"Camera still recording — stop from the menu bar"];
    if (self.onHidePreview != nil) {
        self.onHidePreview();
    }
}

- (void)pauseClicked:(id)sender {
    if (self.onTogglePause != nil) {
        self.onTogglePause();
    }
}

- (void)stopClicked:(id)sender {
    if (self.onStopClicked != nil) {
        self.onStopClicked();
    }
}

- (void)discardClicked:(id)sender {
    if (!_armedToDiscard) {
        _armedToDiscard = YES;
        _discardButton.accentColor = [CSTheme danger];
        _discardButton.active = YES;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) { return; }
            self->_armedToDiscard = NO;
            self->_discardButton.accentColor = [CSTheme videoAccent];
            self->_discardButton.active = NO;
        });
        return;
    }
    if (self.onDiscardClicked != nil) {
        self.onDiscardClicked();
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
    FaceCamRecorder *_stopKeepAlive;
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

- (NSString *)formattedElapsed {
    CFTimeInterval elapsed = self.isPaused
        ? (_pauseStarted - _started - _pausedTotal)
        : (CACurrentMediaTime() - _started - _pausedTotal);
    NSInteger secs = MAX(0, (NSInteger)floor(elapsed));
    if (secs >= 3600) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)(secs / 3600), (long)((secs / 60) % 60), (long)(secs % 60)];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(secs / 60), (long)(secs % 60)];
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
        NSString *clock = [self formattedElapsed];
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
        [panel setResolutionBadge:[CSFaceCamRecordingOptions badgeTextForResolution:self.options.resolution]];
        panel.onTogglePause = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) { return; }
            self.isPaused ? [self resumeRecording] : [self pauseRecording];
        };
        panel.onStopClicked = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil && self.onRequestStop != nil) {
                self.onRequestStop();
            }
        };
        panel.onDiscardClicked = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil && self.onRequestCancel != nil) {
                self.onRequestCancel();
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
    [_previewPanel setElapsedText:[self formattedElapsed] paused:YES];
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
    [_previewPanel setElapsedText:[self formattedElapsed] paused:NO];
    if (!_testMode && _movieOutput.isRecordingPaused) {
        [_movieOutput resumeRecording];
    }
}

- (void)teardownUIAndObservers {
    [[CSHoverTooltipManager sharedManager] cancelHover];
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
    _stopKeepAlive = self;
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
                self->_stopKeepAlive = nil;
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
    _stopKeepAlive = nil;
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

    BOOL savedSuccessfully = [error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] boolValue];
    BOOL hasFile = [[NSFileManager defaultManager] fileExistsAtPath:outputFileURL.path];
    NSURL *finalURL = (error == nil || (savedSuccessfully && hasFile)) ? outputFileURL : nil;
    NSError *finalError = finalURL != nil ? nil : error;

    dispatch_async(dispatch_get_main_queue(), ^{
        FaceCamRecorderCompletionBlock cb = self->_stopCompletion;
        self->_stopCompletion = nil;
        self->_stopKeepAlive = nil;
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
