#import "RecordingControlWindow.h"
#import "CSControls.h"
#import "CSHoverTooltip.h"
#import "CSTheme.h"

static const CGFloat kHeight = 48.0;
static const CGFloat kFrameWidth = 2.0;

@implementation RecordingControlWindow {
    NSArray<NSPanel *> *_frameWindows;
    NSView *_dot;
    NSTextField *_clock;
    CSButton *_camButton, *_pauseButton, *_stopButton, *_discardButton;
    NSTimer *_timer;
    CFTimeInterval _started, _pauseStarted, _pausedTotal;
    BOOL _paused, _running, _armedToDiscard;
}

- (instancetype)initWithRecordedScreenRect:(NSRect)screenRect microphone:(BOOL)microphone systemAudio:(BOOL)systemAudio {
    CGFloat soundWidth = (microphone ? 22.0 : 0.0) + (systemAudio ? 22.0 : 0.0);
    // Status + divider(21) + cam(32) + 6 + pause(86) + 6 + stop(76) + divider(15) + discard(32) + pad
    CGFloat width = 376.0 + soundWidth;
    NSScreen *screen = [NSScreen mainScreen];
    for (NSScreen *candidate in [NSScreen screens]) {
        if (NSPointInRect(NSMakePoint(NSMidX(screenRect), NSMidY(screenRect)), candidate.frame)) {
            screen = candidate;
            break;
        }
    }
    NSRect visible = NSInsetRect(screen.visibleFrame, 12.0, 12.0);
    CGFloat x = MIN(MAX(NSMidX(screenRect) - width / 2.0, NSMinX(visible)), NSMaxX(visible) - width);
    CGFloat y = NSMinY(screenRect) - kHeight - 12.0;
    if (y < NSMinY(visible)) {
        y = NSMaxY(screenRect) + 12.0 + kHeight <= NSMaxY(visible) ? NSMaxY(screenRect) + 12.0 : NSMinY(visible) + 8.0;
    }

    self = [super initWithContentRect:NSMakeRect(floor(x), floor(y), width, kHeight)
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.level = NSStatusWindowLevel;
    self.hidesOnDeactivate = NO;
    self.becomesKeyOnlyIfNeeded = YES;
    self.releasedWhenClosed = NO;
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.movableByWindowBackground = YES;
    self.sharingType = NSWindowSharingNone;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;

    NSView *bar = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, width, kHeight)];
    bar.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    bar.wantsLayer = YES;
    bar.layer.cornerRadius = CSRadiusLarge;
    bar.layer.borderWidth = 1.0;
    __block NSColor *coral = nil;
    __block NSColor *hudBorder = nil;
    [CSTheme drawForView:bar block:^{
        bar.layer.backgroundColor = [CSTheme hudSurface].CGColor;
        bar.layer.borderColor = [CSTheme hudBorder].CGColor;
        coral = [CSTheme videoAccent];
        hudBorder = [CSTheme hudBorder];
    }];
    self.contentView = bar;

    _dot = [CSControls fillViewWithFrame:NSMakeRect(16.0, 19.0, 10.0, 10.0) color:coral];
    _dot.layer.cornerRadius = 5.0;
    [bar addSubview:_dot];
    _clock = [CSControls labelWithString:@"0:00" size:13.0 weight:NSFontWeightSemibold color:[NSColor whiteColor]];
    _clock.font = [NSFont monospacedDigitSystemFontOfSize:13.0 weight:NSFontWeightSemibold];
    _clock.frame = NSMakeRect(34.0, 15.5, 52.0, 17.0);
    [bar addSubview:_clock];

    CGFloat iconX = 88.0;
    for (NSString *name in @[microphone ? @"mic.fill" : @"", systemAudio ? @"speaker.wave.2.fill" : @""]) {
        if (name.length == 0) {
            continue;
        }
        NSImageView *icon = [NSImageView imageViewWithImage:[CSTheme tintedSymbol:name pointSize:11.5 weight:NSFontWeightMedium
                                                                            color:[NSColor colorWithWhite:1.0 alpha:0.78]]];
        icon.frame = NSMakeRect(iconX, 15.0, 18.0, 18.0);
        icon.toolTip = [name hasPrefix:@"mic"] ? @"Recording microphone" : @"Recording Mac sound";
        [bar addSubview:icon];
        iconX += 22.0;
    }

    // Crisp hairline divider separating status cluster from action buttons.
    CGFloat div1X = iconX + 6.0;
    [bar addSubview:[CSControls fillViewWithFrame:NSMakeRect(div1X, 14.0, 1.0, 20.0) color:hudBorder]];
    CGFloat btnX = div1X + 11.0;

    _camButton = [self hudButton:nil symbol:@"video.slash" action:@selector(faceCamClicked:) x:btnX width:32.0];
    btnX += 38.0;
    _pauseButton = [self hudButton:@"Pause" symbol:@"pause.fill" action:@selector(pauseClicked:) x:btnX width:86.0];
    btnX += 92.0;
    _stopButton = [self hudButton:@"Stop" symbol:@"stop.fill" action:@selector(stopClicked:) x:btnX width:76.0];
    _stopButton.kind = CSButtonKindPrimary;
    btnX += 76.0 + 10.0;

    // Extra separation + divider before Discard prevents accidental clicks next to Stop.
    [bar addSubview:[CSControls fillViewWithFrame:NSMakeRect(btnX, 14.0, 1.0, 20.0) color:hudBorder]];
    btnX += 11.0;
    _discardButton = [self hudButton:nil symbol:@"trash" action:@selector(discardClicked:) x:btnX width:32.0];
    _discardButton.kind = CSButtonKindGhost;

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:_camButton title:@"Face cam" shortcut:nil explanation:@"Turns the circular face cam bubble on or off while recording."];
    [tips registerView:_pauseButton title:@"Pause" shortcut:nil explanation:@"Holds the recording. Carry on into the same video when you are ready."];
    [tips registerView:_stopButton title:@"Stop" shortcut:nil explanation:@"Ends the recording and opens it in the editor. Your capture shortcut stops it too."];
    [tips registerView:_discardButton title:@"Discard" shortcut:nil explanation:@"Throws the recording away. Click twice to confirm."];

    [self buildFrameAround:screenRect];
    [self orderFrontRegardless];
    return self;
}

- (CSButton *)hudButton:(nullable NSString *)title symbol:(NSString *)symbol action:(SEL)action x:(CGFloat)x width:(CGFloat)width {
    CSButton *button = [CSButton buttonWithTitle:title symbol:symbol kind:CSButtonKindPlain target:self action:action];
    [CSTheme drawForView:self.contentView block:^{
        button.accentColor = [CSTheme videoAccent];
        button.onAccentColor = [CSTheme onVideoAccent];
    }];
    button.frame = NSMakeRect(x, 9.0, width, 30.0);
    [self.contentView addSubview:button];
    return button;
}

/// Four strips instead of one big window, so the recorded area stays clickable and costs no memory.
- (void)buildFrameAround:(NSRect)rect {
    CGFloat t = kFrameWidth;
    NSRect strips[4] = {
        NSMakeRect(NSMinX(rect) - t, NSMaxY(rect), NSWidth(rect) + t * 2.0, t),
        NSMakeRect(NSMinX(rect) - t, NSMinY(rect) - t, NSWidth(rect) + t * 2.0, t),
        NSMakeRect(NSMinX(rect) - t, NSMinY(rect), t, NSHeight(rect)),
        NSMakeRect(NSMaxX(rect), NSMinY(rect), t, NSHeight(rect))
    };
    __block NSColor *coral = nil;
    [CSTheme drawForView:self.contentView block:^{
        coral = [CSTheme videoAccent];
    }];
    NSMutableArray<NSPanel *> *windows = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        NSPanel *strip = [[NSPanel alloc] initWithContentRect:strips[i]
                                                    styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                      backing:NSBackingStoreBuffered defer:NO];
        strip.level = NSStatusWindowLevel - 1;
        strip.hidesOnDeactivate = NO;
        strip.releasedWhenClosed = NO;
        strip.ignoresMouseEvents = YES;
        strip.hasShadow = NO;
        strip.sharingType = NSWindowSharingNone;
        strip.backgroundColor = coral;
        strip.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                                   NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
        [strip orderFrontRegardless];
        [windows addObject:strip];
    }
    _frameWindows = windows;
}

#pragma mark Clock

- (void)countDownFrom:(NSInteger)seconds completion:(dispatch_block_t)completion {
    BOOL waiting = seconds > 0;
    _pauseButton.enabled = !waiting;
    _stopButton.enabled = !waiting;
    if (waiting) {
        _clock.stringValue = [NSString stringWithFormat:@"in %ld", (long)seconds];
        __weak typeof(self) weakSelf = self;
        _timer = [NSTimer timerWithTimeInterval:1.0 repeats:NO block:^(NSTimer *timer) {
            [weakSelf countDownFrom:seconds - 1 completion:completion];
        }];
        [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
        return;
    }
    _started = CACurrentMediaTime();
    _running = YES;
    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) { [weakSelf tick]; }];
    _timer.tolerance = 0.1;
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    [self tick];
    completion();
}

- (void)tick {
    if (_paused || !_running) {
        return;
    }
    NSInteger total = (NSInteger)floor(CACurrentMediaTime() - _started - _pausedTotal);
    NSString *text = total >= 3600
        ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)total / 3600, (long)(total / 60) % 60, (long)total % 60]
        : [NSString stringWithFormat:@"%ld:%02ld", (long)total / 60, (long)total % 60];
    if (![text isEqualToString:_clock.stringValue]) {
        _clock.stringValue = text;
        if (self.onTick != nil) {
            self.onTick(text);
        }
    }
}

- (void)setPaused:(BOOL)paused {
    if (_paused == paused) {
        return;
    }
    _paused = paused;
    if (paused) {
        _pauseStarted = CACurrentMediaTime();
    } else {
        _pausedTotal += CACurrentMediaTime() - _pauseStarted;
    }
    _pauseButton.title = paused ? @"Resume" : @"Pause";
    _pauseButton.symbolName = paused ? @"play.fill" : @"pause.fill";
    __block NSColor *color = nil;
    [CSTheme drawForView:self.contentView block:^{
        color = paused ? [CSTheme warning] : [CSTheme videoAccent];
    }];
    _dot.layer.backgroundColor = color.CGColor;
    for (NSPanel *strip in _frameWindows) {
        strip.backgroundColor = color;
    }
}

- (void)setFaceCamEnabled:(BOOL)enabled {
    _camButton.active = enabled;
    _camButton.symbolName = enabled ? @"video.fill" : @"video.slash";
}

#pragma mark Actions

- (void)faceCamClicked:(id)sender { if (self.onToggleFaceCam != nil) { self.onToggleFaceCam(); } }
- (void)pauseClicked:(id)sender { if (self.onPauseResume != nil) { self.onPauseResume(); } }
- (void)stopClicked:(id)sender { if (self.onStop != nil) { self.onStop(); } }

- (void)discardClicked:(id)sender {
    // One stray click should not throw away a long recording.
    if (_running && !_armedToDiscard) {
        _armedToDiscard = YES;
        __block NSColor *danger = nil;
        __block NSColor *coral = nil;
        [CSTheme drawForView:self.contentView block:^{
            danger = [CSTheme danger];
            coral = [CSTheme videoAccent];
        }];
        _discardButton.accentColor = danger;
        _discardButton.active = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            self->_armedToDiscard = NO;
            self->_discardButton.accentColor = coral;
            self->_discardButton.active = NO;
        });
        return;
    }
    if (self.onCancel != nil) {
        self.onCancel();
    }
}

- (void)dismissAllOverlays {
    [[CSHoverTooltipManager sharedManager] cancelHover];
    [_timer invalidate];
    _timer = nil;
    self.onPauseResume = self.onStop = self.onCancel = self.onToggleFaceCam = nil;
    self.onTick = nil;
    for (NSPanel *strip in _frameWindows) {
        [strip close];
    }
    _frameWindows = @[];
    [self close];
}

- (void)dealloc { [_timer invalidate]; }

@end
