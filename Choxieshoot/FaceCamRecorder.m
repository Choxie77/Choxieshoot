#import "FaceCamRecorder.h"
#import "CSControls.h"
#import "CSHoverTooltip.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

static const NSSize kStudioSize = {560.0, 368.0}; // 560x316 video + 52 control bar
static const NSSize kCornerSize = {320.0, 224.0}; // 320x180 video + 44 control bar
static const CGFloat kBarHeightStudio = 52.0;
static const CGFloat kBarHeightCorner = 44.0;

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

#pragma mark - Camera Studio Window

@interface CSFaceCamStudioWindow : NSPanel
@property (nonatomic, strong, readonly) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic) BOOL compactMode;

@property (nonatomic, copy, nullable) dispatch_block_t onStartClicked;
@property (nonatomic, copy, nullable) dispatch_block_t onCancelClicked;
@property (nonatomic, copy, nullable) dispatch_block_t onToggleMic;
@property (nonatomic, copy, nullable) dispatch_block_t onTogglePause;
@property (nonatomic, copy, nullable) dispatch_block_t onStopClicked;
@property (nonatomic, copy, nullable) dispatch_block_t onDiscardClicked;

- (void)applyState:(CSFaceCamState)state
       elapsedText:(NSString *)elapsedText
  countdownNumber:(NSInteger)countdownNumber
        micEnabled:(BOOL)micEnabled
   resolutionBadge:(NSString *)badge
          mirrored:(BOOL)mirrored;
- (void)pulseCountdownNumber:(NSInteger)number;
- (void)toggleCompactModeAnimated:(BOOL)animated;
@end

@implementation CSFaceCamStudioWindow {
    NSView *_root;
    NSView *_videoHost;
    AVCaptureVideoPreviewLayer *_previewLayer;
    NSView *_countdownScrim;
    NSView *_countdownDisc;
    NSTextField *_countdownLabel;

    NSView *_statusPill;
    NSView *_recDot;
    NSTextField *_stateLabel;
    NSTextField *_clockLabel;

    NSView *_resPill;
    NSTextField *_resBadge;

    NSView *_bar;
    NSView *_barLine;
    NSView *_barDivider;

    // Preview / Countdown controls
    CSButton *_micButton;
    CSButton *_cancelButton;
    CSButton *_startButton;

    // Recording / Paused controls
    CSButton *_resizeButton;
    CSButton *_pauseButton;
    CSButton *_stopButton;
    CSButton *_discardButton;

    CSFaceCamState _currentState;
    BOOL _armedToDiscard;
    BOOL _compactMode;
    id _keyMonitor;
}

- (instancetype)init {
    NSScreen *screen = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);
    NSRect frame = NSMakeRect(floor(NSMidX(vis) - kStudioSize.width / 2.0),
                              floor(NSMidY(vis) - kStudioSize.height / 2.0),
                              kStudioSize.width,
                              kStudioSize.height);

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

    _root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kStudioSize.width, kStudioSize.height)];
    _root.wantsLayer = YES;
    _root.layer.cornerRadius = 16.0;
    _root.layer.masksToBounds = YES;
    _root.layer.borderWidth = 1.0;
    _root.layer.backgroundColor = [CSTheme hudSurface].CGColor;
    _root.layer.borderColor = [CSTheme hudBorder].CGColor;
    self.contentView = _root;

    // Video preview surface
    _videoHost = [[NSView alloc] initWithFrame:NSZeroRect];
    _videoHost.wantsLayer = YES;
    _videoHost.layer.backgroundColor = [NSColor colorWithWhite:0.05 alpha:1.0].CGColor;
    _videoHost.layer.masksToBounds = YES;
    [_root addSubview:_videoHost];

    _previewLayer = [[AVCaptureVideoPreviewLayer alloc] init];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _previewLayer.anchorPoint = CGPointMake(0.5, 0.5);
    [_videoHost.layer addSublayer:_previewLayer];

    // Countdown overlay right inside the camera frame
    _countdownScrim = [[NSView alloc] initWithFrame:NSZeroRect];
    _countdownScrim.wantsLayer = YES;
    _countdownScrim.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.42].CGColor;
    _countdownScrim.hidden = YES;
    [_videoHost addSubview:_countdownScrim];

    CGFloat discSize = 128.0;
    _countdownDisc = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, discSize, discSize)];
    _countdownDisc.wantsLayer = YES;
    _countdownDisc.layer.cornerRadius = discSize / 2.0;
    _countdownDisc.layer.backgroundColor = [[CSTheme hudSurface] colorWithAlphaComponent:0.92].CGColor;
    _countdownDisc.layer.borderWidth = 3.0;
    _countdownDisc.layer.borderColor = [CSTheme videoAccent].CGColor;
    [_countdownScrim addSubview:_countdownDisc];

    _countdownLabel = [CSControls labelWithString:@"3" size:56.0 weight:NSFontWeightBold color:[NSColor whiteColor]];
    _countdownLabel.font = [NSFont monospacedDigitSystemFontOfSize:56.0 weight:NSFontWeightBold];
    _countdownLabel.alignment = NSTextAlignmentCenter;
    _countdownLabel.frame = NSMakeRect(0, 34.0, discSize, 62.0);
    [_countdownDisc addSubview:_countdownLabel];

    // Top-left floating status pill
    _statusPill = [[NSView alloc] initWithFrame:NSMakeRect(12.0, 0, 114.0, 24.0)];
    _statusPill.wantsLayer = YES;
    _statusPill.layer.cornerRadius = 12.0;
    _statusPill.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.60].CGColor;
    [_videoHost addSubview:_statusPill];

    _recDot = [CSControls fillViewWithFrame:NSMakeRect(9.0, 8.0, 8.0, 8.0) color:[CSTheme success]];
    _recDot.layer.cornerRadius = 4.0;
    [_statusPill addSubview:_recDot];

    _stateLabel = [CSControls labelWithString:@"READY" size:9.5 weight:NSFontWeightBold color:[NSColor whiteColor]];
    _stateLabel.frame = NSMakeRect(22.0, 5.0, 44.0, 14.0);
    [_statusPill addSubview:_stateLabel];

    _clockLabel = [CSControls labelWithString:@"" size:11.0 weight:NSFontWeightSemibold color:[NSColor whiteColor]];
    _clockLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.0 weight:NSFontWeightSemibold];
    _clockLabel.alignment = NSTextAlignmentRight;
    _clockLabel.frame = NSMakeRect(54.0, 4.5, 50.0, 15.0);
    [_statusPill addSubview:_clockLabel];

    // Top-right resolution badge
    _resPill = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 52.0, 24.0)];
    _resPill.wantsLayer = YES;
    _resPill.layer.cornerRadius = 12.0;
    _resPill.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.60].CGColor;
    [_videoHost addSubview:_resPill];

    _resBadge = [CSControls labelWithString:@"1080p" size:9.5 weight:NSFontWeightSemibold color:[NSColor colorWithWhite:1.0 alpha:0.92]];
    _resBadge.alignment = NSTextAlignmentCenter;
    _resBadge.frame = NSMakeRect(0, 5.0, 52.0, 14.0);
    [_resPill addSubview:_resBadge];

    // Bottom control bar
    _bar = [CSControls fillViewWithFrame:NSZeroRect color:[CSTheme hudSurface]];
    [_root addSubview:_bar];
    _barLine = [CSControls fillViewWithFrame:NSZeroRect color:[CSTheme hudBorder]];
    [_bar addSubview:_barLine];
    _barDivider = [CSControls fillViewWithFrame:NSZeroRect color:[CSTheme hudBorder]];
    [_bar addSubview:_barDivider];

    NSColor *coral = [CSTheme videoAccent];
    NSColor *onCoral = [CSTheme onVideoAccent];

    // Preview controls
    _micButton = [self makeButton:@"Mic" symbol:@"mic.fill" kind:CSButtonKindPlain action:@selector(micClicked:) coral:coral onCoral:onCoral];
    _cancelButton = [self makeButton:@"Cancel" symbol:nil kind:CSButtonKindGhost action:@selector(cancelClicked:) coral:coral onCoral:onCoral];
    _startButton = [self makeButton:@"Start Recording" symbol:@"record.circle" kind:CSButtonKindPrimary action:@selector(startClicked:) coral:coral onCoral:onCoral];

    // Recording controls
    _resizeButton = [self makeButton:nil symbol:@"arrow.down.right.and.arrow.up.left" kind:CSButtonKindPlain action:@selector(resizeClicked:) coral:coral onCoral:onCoral];
    _pauseButton = [self makeButton:@"Pause" symbol:@"pause.fill" kind:CSButtonKindPlain action:@selector(pauseClicked:) coral:coral onCoral:onCoral];
    _stopButton = [self makeButton:@"Stop" symbol:@"stop.fill" kind:CSButtonKindPrimary action:@selector(stopClicked:) coral:coral onCoral:onCoral];
    _discardButton = [self makeButton:nil symbol:@"trash" kind:CSButtonKindGhost action:@selector(discardClicked:) coral:coral onCoral:onCoral];

    for (NSView *b in @[_micButton, _cancelButton, _startButton, _resizeButton, _pauseButton, _stopButton, _discardButton]) {
        [_bar addSubview:b];
    }

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:_micButton title:@"Microphone" shortcut:nil explanation:@"Toggle recording your voice with the camera."];
    [tips registerView:_cancelButton title:@"Cancel" shortcut:@"Esc" explanation:@"Close the camera preview without recording."];
    [tips registerView:_startButton title:@"Start Recording" shortcut:@"↩" explanation:@"Begins recording full-frame camera video."];
    [tips registerView:_resizeButton title:@"Resize preview" shortcut:nil explanation:@"Shrink to a corner preview while you work, or expand back to Studio size."];
    [tips registerView:_pauseButton title:@"Pause" shortcut:nil explanation:@"Pauses recording into the same video file."];
    [tips registerView:_stopButton title:@"Stop" shortcut:nil explanation:@"Finishes the recording and opens it in the video editor."];
    [tips registerView:_discardButton title:@"Discard" shortcut:nil explanation:@"Throws this take away. Click twice to confirm."];

    [self layoutSubviews];
    [self installKeyMonitor];
    return self;
}

- (CSButton *)makeButton:(nullable NSString *)title
                  symbol:(nullable NSString *)symbol
                    kind:(CSButtonKind)kind
                  action:(SEL)action
                   coral:(NSColor *)coral
                 onCoral:(NSColor *)onCoral {
    CSButton *btn = [CSButton buttonWithTitle:title symbol:symbol kind:kind target:self action:action];
    btn.accentColor = coral;
    btn.onAccentColor = onCoral;
    btn.symbolSize = 11.5;
    return btn;
}

- (void)installKeyMonitor {
    if (_keyMonitor != nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    _keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self.isVisible) {
            return event;
        }
        if (self->_currentState == CSFaceCamStatePreview) {
            if (event.keyCode == 36 || event.keyCode == 76) { // Return / Enter
                [self startClicked:nil];
                return nil;
            }
            if (event.keyCode == 53) { // Escape
                [self cancelClicked:nil];
                return nil;
            }
        } else if (self->_currentState == CSFaceCamStateCountdown) {
            if (event.keyCode == 53) { // Escape cancels countdown
                [self cancelClicked:nil];
                return nil;
            }
        }
        return event;
    }];
}

- (AVCaptureVideoPreviewLayer *)previewLayer { return _previewLayer; }
- (BOOL)compactMode { return _compactMode; }

- (void)layoutSubviews {
    CGFloat w = NSWidth(_root.bounds);
    CGFloat h = NSHeight(_root.bounds);
    CGFloat barH = _compactMode ? kBarHeightCorner : kBarHeightStudio;
    CGFloat videoH = MAX(0.0, h - barH);

    _videoHost.frame = NSMakeRect(0, barH, w, videoH);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _previewLayer.bounds = _videoHost.bounds;
    _previewLayer.position = CGPointMake(NSMidX(_videoHost.bounds), NSMidY(_videoHost.bounds));
    [CATransaction commit];

    _countdownScrim.frame = _videoHost.bounds;
    CGFloat discSize = _compactMode ? 96.0 : 128.0;
    _countdownDisc.frame = NSMakeRect(floor((w - discSize) / 2.0), floor((videoH - discSize) / 2.0), discSize, discSize);
    _countdownDisc.layer.cornerRadius = discSize / 2.0;
    _countdownLabel.font = [NSFont monospacedDigitSystemFontOfSize:(_compactMode ? 42.0 : 56.0) weight:NSFontWeightBold];
    _countdownLabel.frame = NSMakeRect(0, floor((discSize - (_compactMode ? 48.0 : 62.0)) / 2.0), discSize, _compactMode ? 48.0 : 62.0);

    CGFloat pad = _compactMode ? 10.0 : 12.0;
    BOOL showClock = (_currentState == CSFaceCamStateRecording || _currentState == CSFaceCamStatePaused);
    CGFloat pillW = showClock ? 114.0 : 72.0;
    _statusPill.frame = NSMakeRect(pad, videoH - pad - 24.0, pillW, 24.0);
    _clockLabel.hidden = !showClock;
    _resPill.frame = NSMakeRect(w - pad - 52.0, videoH - pad - 24.0, 52.0, 24.0);

    _bar.frame = NSMakeRect(0, 0, w, barH);
    _barLine.frame = NSMakeRect(0, barH - 1.0, w, 1.0);

    CGFloat btnH = _compactMode ? 28.0 : 32.0;
    CGFloat btnY = floor((barH - btnH) / 2.0);

    BOOL isPreview = (_currentState == CSFaceCamStatePreview || _currentState == CSFaceCamStateCountdown);
    _micButton.hidden = !isPreview;
    _cancelButton.hidden = !isPreview;
    _startButton.hidden = !isPreview;

    _resizeButton.hidden = isPreview;
    _pauseButton.hidden = isPreview;
    _stopButton.hidden = isPreview;
    _discardButton.hidden = isPreview;
    _barDivider.hidden = isPreview;

    if (isPreview) {
        _micButton.frame = NSMakeRect(pad, btnY, MAX(68.0, [_micButton fittingWidth]), btnH);
        CGFloat startW = MAX(142.0, [_startButton fittingWidth]);
        CGFloat cancelW = MAX(72.0, [_cancelButton fittingWidth]);
        _startButton.frame = NSMakeRect(w - pad - startW, btnY, startW, btnH);
        _cancelButton.frame = NSMakeRect(NSMinX(_startButton.frame) - 8.0 - cancelW, btnY, cancelW, btnH);
        _startButton.enabled = (_currentState == CSFaceCamStatePreview);
        _cancelButton.title = (_currentState == CSFaceCamStateCountdown) ? @"Abort" : @"Cancel";
    } else {
        CGFloat x = pad;
        _resizeButton.symbolName = _compactMode ? @"arrow.up.left.and.arrow.down.right" : @"arrow.down.right.and.arrow.up.left";
        _resizeButton.frame = NSMakeRect(x, btnY, 32.0, btnH);
        x += 38.0;
        _barDivider.frame = NSMakeRect(x, floor((barH - 20.0) / 2.0), 1.0, 20.0);
        x += 10.0;
        CGFloat pauseW = MAX(78.0, [_pauseButton fittingWidth]);
        _pauseButton.frame = NSMakeRect(x, btnY, pauseW, btnH);
        x += pauseW + 8.0;
        CGFloat stopW = MAX(72.0, [_stopButton fittingWidth]);
        _stopButton.frame = NSMakeRect(x, btnY, stopW, btnH);
        _discardButton.frame = NSMakeRect(w - pad - 32.0, btnY, 32.0, btnH);
    }
}

- (void)startPulseAnimation {
    if ([_recDot.layer animationForKey:@"recPulse"] != nil) {
        return;
    }
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = @(1.0);
    pulse.toValue = @(0.35);
    pulse.duration = 0.85;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [_recDot.layer addAnimation:pulse forKey:@"recPulse"];
}

- (void)stopPulseAnimation {
    [_recDot.layer removeAnimationForKey:@"recPulse"];
    _recDot.layer.opacity = 1.0;
}

- (void)pulseCountdownNumber:(NSInteger)number {
    _countdownLabel.stringValue = [NSString stringWithFormat:@"%ld", (long)MAX(1, number)];
    CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    scale.fromValue = @(1.15);
    scale.toValue = @(1.0);
    scale.duration = 0.28;
    scale.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    _countdownDisc.layer.anchorPoint = CGPointMake(0.5, 0.5);
    _countdownDisc.layer.position = CGPointMake(NSMidX(_countdownScrim.bounds), NSMidY(_countdownScrim.bounds));
    [_countdownDisc.layer addAnimation:scale forKey:@"pulse"];
}

- (void)applyState:(CSFaceCamState)state
       elapsedText:(NSString *)elapsedText
  countdownNumber:(NSInteger)countdownNumber
        micEnabled:(BOOL)micEnabled
   resolutionBadge:(NSString *)badge
          mirrored:(BOOL)mirrored {
    _currentState = state;
    _resBadge.stringValue = badge ?: @"1080p";
    _micButton.active = micEnabled;
    _micButton.symbolName = micEnabled ? @"mic.fill" : @"mic.slash";
    _micButton.title = micEnabled ? @"Mic on" : @"Mic off";

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _previewLayer.transform = CATransform3DMakeScale(mirrored ? -1.0 : 1.0, 1.0, 1.0);
    [CATransaction commit];

    _countdownScrim.hidden = (state != CSFaceCamStateCountdown);
    if (state == CSFaceCamStateCountdown) {
        _stateLabel.stringValue = @"READY";
        _recDot.layer.backgroundColor = [CSTheme warning].CGColor;
        [self stopPulseAnimation];
        [self pulseCountdownNumber:countdownNumber];
    } else if (state == CSFaceCamStatePreview) {
        _stateLabel.stringValue = @"READY";
        _recDot.layer.backgroundColor = [CSTheme success].CGColor;
        [self stopPulseAnimation];
    } else if (state == CSFaceCamStateRecording) {
        _stateLabel.stringValue = @"REC";
        _clockLabel.stringValue = elapsedText ?: @"0:00";
        _pauseButton.title = @"Pause";
        _pauseButton.symbolName = @"pause.fill";
        _recDot.layer.backgroundColor = [CSTheme videoAccent].CGColor;
        [self startPulseAnimation];
    } else if (state == CSFaceCamStatePaused) {
        _stateLabel.stringValue = @"HOLD";
        _clockLabel.stringValue = elapsedText ?: @"0:00";
        _pauseButton.title = @"Resume";
        _pauseButton.symbolName = @"play.fill";
        _recDot.layer.backgroundColor = [CSTheme warning].CGColor;
        [self stopPulseAnimation];
    }
    [self layoutSubviews];
}

- (void)toggleCompactModeAnimated:(BOOL)animated {
    _compactMode = !_compactMode;
    NSSize targetSize = _compactMode ? kCornerSize : kStudioSize;
    NSScreen *screen = self.screen ?: [NSScreen mainScreen];
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);
    NSRect next;
    if (_compactMode) {
        next = NSMakeRect(floor(NSMaxX(vis) - targetSize.width - 22.0),
                          floor(NSMinY(vis) + 22.0),
                          targetSize.width,
                          targetSize.height);
    } else {
        next = NSMakeRect(floor(NSMidX(vis) - targetSize.width / 2.0),
                          floor(NSMidY(vis) - targetSize.height / 2.0),
                          targetSize.width,
                          targetSize.height);
    }
    [self setFrame:next display:YES animate:animated];
    _root.frame = NSMakeRect(0, 0, targetSize.width, targetSize.height);
    [self layoutSubviews];
}

- (void)micClicked:(id)sender { if (self.onToggleMic != nil) { self.onToggleMic(); } }
- (void)cancelClicked:(id)sender { if (self.onCancelClicked != nil) { self.onCancelClicked(); } }
- (void)startClicked:(id)sender { if (self.onStartClicked != nil) { self.onStartClicked(); } }
- (void)resizeClicked:(id)sender { [self toggleCompactModeAnimated:YES]; }
- (void)pauseClicked:(id)sender { if (self.onTogglePause != nil) { self.onTogglePause(); } }
- (void)stopClicked:(id)sender { if (self.onStopClicked != nil) { self.onStopClicked(); } }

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

- (void)close {
    if (_keyMonitor != nil) {
        [NSEvent removeMonitor:_keyMonitor];
        _keyMonitor = nil;
    }
    [[CSHoverTooltipManager sharedManager] cancelHover];
    [super close];
}

- (void)dealloc {
    if (_keyMonitor != nil) {
        [NSEvent removeMonitor:_keyMonitor];
    }
}

@end

#pragma mark - FaceCamRecorder

@interface FaceCamRecorder () <AVCaptureFileOutputRecordingDelegate>
@property (atomic, readwrite) CSFaceCamState state;
@property (atomic, readwrite) BOOL isRecording;
@property (atomic, readwrite) BOOL isPaused;
@property (nonatomic, readwrite, nullable) NSURL *outputURL;
@end

@implementation FaceCamRecorder {
    dispatch_queue_t _queue;
    AVCaptureSession *_session;
    AVCaptureDeviceInput *_audioInput;
    AVCaptureMovieFileOutput *_movieOutput;
    CSFaceCamStudioWindow *_studioWindow;
    id _runtimeErrorObserver;
    NSTimer *_tickTimer;
    NSTimer *_countdownTimer;
    CFTimeInterval _started;
    CFTimeInterval _pauseStarted;
    CFTimeInterval _pausedTotal;
    FaceCamRecorderCompletionBlock _stopCompletion;
    FaceCamRecorder *_stopKeepAlive;
    BOOL _cancelled;
    BOOL _testMode;
    BOOL _sessionConfigured;
}

- (instancetype)initWithOptions:(CSFaceCamRecordingOptions *)options {
    if ((self = [super init])) {
        _options = options ?: [CSFaceCamRecordingOptions optionsFromPreferences];
        _queue = dispatch_queue_create("com.choxieshoot.facecamrecorder", DISPATCH_QUEUE_SERIAL);
        _testMode = getenv("CS_TEST_MODE") != NULL;
        _state = CSFaceCamStateIdle;
        NSString *name = [NSString stringWithFormat:@"Choxieshoot-FaceCam-%@.mov", [NSUUID UUID].UUIDString];
        _outputURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    }
    return self;
}

- (void)transitionToState:(CSFaceCamState)newState {
    self.state = newState;
    self.isRecording = (newState == CSFaceCamStateRecording || newState == CSFaceCamStatePaused);
    self.isPaused = (newState == CSFaceCamStatePaused);
    [self refreshStudioWindow];
    if (self.onStateChanged != nil) {
        self.onStateChanged(newState);
    }
}

- (void)refreshStudioWindow {
    [_studioWindow applyState:self.state
                  elapsedText:[self formattedElapsed]
             countdownNumber:0
                   micEnabled:self.options.microphone
              resolutionBadge:[CSFaceCamRecordingOptions badgeTextForResolution:self.options.resolution]
                     mirrored:self.options.mirroredPreview];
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
    if (!self.isRecording) {
        return @"0:00";
    }
    CFTimeInterval elapsed = self.isPaused
        ? (_pauseStarted - _started - _pausedTotal)
        : (CACurrentMediaTime() - _started - _pausedTotal);
    NSInteger secs = MAX(0, (NSInteger)floor(elapsed));
    if (secs >= 3600) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)(secs / 3600), (long)((secs / 60) % 60), (long)(secs % 60)];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(secs / 60), (long)(secs % 60)];
}

- (BOOL)ensureSessionConfiguredWithError:(NSError * _Nullable * _Nullable)error {
    if (_sessionConfigured) {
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
                _audioInput = audioInput;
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
    _sessionConfigured = YES;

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
    return YES;
}

- (void)ensureStudioWindow {
    if (_studioWindow != nil) {
        return;
    }
    CSFaceCamStudioWindow *win = [[CSFaceCamStudioWindow alloc] init];
    if (_session != nil) {
        win.previewLayer.session = _session;
    }
    __weak typeof(self) weakSelf = self;
    win.onToggleMic = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.state != CSFaceCamStatePreview) { return; }
        BOOL next = !self.options.microphone;
        self.options.microphone = next;
        [CSPrefs setBool:next forKey:CSCreatorFaceCamMicKey];
        [self updateAudioInputOnQueue:next];
        [self refreshStudioWindow];
    };
    win.onStartClicked = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.state != CSFaceCamStatePreview) { return; }
        NSInteger cd = [CSPrefs integerForKey:CSVideoCountdownKey];
        if (cd > 0) {
            [self startWithCountdown:cd];
        } else {
            NSError *err = nil;
            [self startRecordingWithError:&err];
        }
    };
    win.onCancelClicked = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) { return; }
        if (self.state == CSFaceCamStateCountdown) {
            [self->_countdownTimer invalidate];
            self->_countdownTimer = nil;
            [self transitionToState:CSFaceCamStatePreview];
            return;
        }
        [self cancelRecording];
        if (self.onRequestCancel != nil) {
            self.onRequestCancel();
        }
    };
    win.onTogglePause = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) { return; }
        self.isPaused ? [self resumeRecording] : [self pauseRecording];
    };
    win.onStopClicked = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self != nil && self.onRequestStop != nil) {
            self.onRequestStop();
        }
    };
    win.onDiscardClicked = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self != nil && self.onRequestCancel != nil) {
            self.onRequestCancel();
        }
    };
    _studioWindow = win;
}

- (void)updateAudioInputOnQueue:(BOOL)enabled {
    if (_testMode || _session == nil) {
        return;
    }
    AVCaptureSession *session = _session;
    dispatch_async(_queue, ^{
        [session beginConfiguration];
        if (!enabled && self->_audioInput != nil) {
            [session removeInput:self->_audioInput];
            self->_audioInput = nil;
        } else if (enabled && self->_audioInput == nil) {
            AVCaptureDevice *mic = [self resolveMicrophone];
            if (mic != nil) {
                AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:mic error:nil];
                if (input != nil && [session canAddInput:input]) {
                    [session addInput:input];
                    self->_audioInput = input;
                }
            }
        }
        [session commitConfiguration];
    });
}

- (BOOL)openPreviewWithError:(NSError * _Nullable * _Nullable)error {
    if (_testMode) {
        [self transitionToState:CSFaceCamStatePreview];
        return YES;
    }
    if (![self ensureSessionConfiguredWithError:error]) {
        return NO;
    }
    _cancelled = NO;
    [self ensureStudioWindow];
    [self transitionToState:CSFaceCamStatePreview];
    [_studioWindow orderFrontRegardless];

    AVCaptureSession *session = _session;
    dispatch_async(_queue, ^{
        if (!self->_cancelled && !session.isRunning) {
            [session startRunning];
        }
    });
    return YES;
}

- (void)startWithCountdown:(NSInteger)seconds {
    if (seconds <= 0 || _testMode) {
        NSError *err = nil;
        [self startRecordingWithError:&err];
        return;
    }
    [_countdownTimer invalidate];
    _countdownTimer = nil;

    __block NSInteger remaining = seconds;
    self.state = CSFaceCamStateCountdown;
    [_studioWindow applyState:CSFaceCamStateCountdown
                  elapsedText:@""
             countdownNumber:remaining
                   micEnabled:self.options.microphone
              resolutionBadge:[CSFaceCamRecordingOptions badgeTextForResolution:self.options.resolution]
                     mirrored:self.options.mirroredPreview];
    if (self.onStateChanged != nil) {
        self.onStateChanged(CSFaceCamStateCountdown);
    }
    if (self.onTick != nil) {
        self.onTick([NSString stringWithFormat:@"in %ld", (long)remaining]);
    }

    __weak typeof(self) weakSelf = self;
    _countdownTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.state != CSFaceCamStateCountdown) {
            [timer invalidate];
            return;
        }
        remaining--;
        if (remaining > 0) {
            [self->_studioWindow pulseCountdownNumber:remaining];
            if (self.onTick != nil) {
                self.onTick([NSString stringWithFormat:@"in %ld", (long)remaining]);
            }
        } else {
            [timer invalidate];
            self->_countdownTimer = nil;
            NSError *err = nil;
            [self startRecordingWithError:&err];
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:_countdownTimer forMode:NSRunLoopCommonModes];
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
        [self refreshStudioWindow];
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
        _cancelled = NO;
        [self startClockTimer];
        [self transitionToState:CSFaceCamStateRecording];
        return YES;
    }
    if (![self ensureSessionConfiguredWithError:error]) {
        return NO;
    }
    _cancelled = NO;
    [self ensureStudioWindow];
    [self startClockTimer];
    [self transitionToState:CSFaceCamStateRecording];
    [_studioWindow orderFrontRegardless];

    NSURL *outputURL = self.outputURL;
    AVCaptureSession *session = _session;
    AVCaptureMovieFileOutput *movieOutput = _movieOutput;
    __weak typeof(self) weakSelf = self;
    dispatch_async(_queue, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_cancelled) {
            return;
        }
        if (!session.isRunning) {
            [session startRunning];
        }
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
    _pauseStarted = CACurrentMediaTime();
    [self transitionToState:CSFaceCamStatePaused];
    if (!_testMode && _movieOutput.isRecording) {
        [_movieOutput pauseRecording];
    }
}

- (void)resumeRecording {
    if (!self.isRecording || !self.isPaused) {
        return;
    }
    _pausedTotal += CACurrentMediaTime() - _pauseStarted;
    [self transitionToState:CSFaceCamStateRecording];
    if (!_testMode && _movieOutput.isRecordingPaused) {
        [_movieOutput resumeRecording];
    }
}

- (void)teardownUIAndObservers {
    [_countdownTimer invalidate];
    _countdownTimer = nil;
    [self stopClockTimer];
    if (_runtimeErrorObserver != nil) {
        [[NSNotificationCenter defaultCenter] removeObserver:_runtimeErrorObserver];
        _runtimeErrorObserver = nil;
    }
    if (_studioWindow != nil) {
        _studioWindow.previewLayer.session = nil;
        [_studioWindow close];
        _studioWindow = nil;
    }
}

- (void)stopRecordingWithCompletion:(FaceCamRecorderCompletionBlock)completion {
    if (!self.isRecording) {
        [self teardownUIAndObservers];
        self.state = CSFaceCamStateIdle;
        if (completion != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil); });
        }
        return;
    }
    self.isRecording = NO;
    self.isPaused = NO;
    self.state = CSFaceCamStateIdle;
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
                self->_audioInput = nil;
                self->_sessionConfigured = NO;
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
    self.state = CSFaceCamStateIdle;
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
    _audioInput = nil;
    _sessionConfigured = NO;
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
    _audioInput = nil;
    _sessionConfigured = NO;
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
