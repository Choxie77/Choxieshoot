#import "RecordingControlWindow.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import "CSHoverTooltip.h"
#import <malloc/malloc.h>

#pragma mark - RecordingRegionBorderView

@interface RecordingRegionBorderView : NSView
@property (nonatomic) BOOL horizontal;
@property (nonatomic) BOOL paused;
@end

@implementation RecordingRegionBorderView

- (BOOL)isOpaque {
    return NO;
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    NSColor *strokeColor = self.paused
        ? [NSColor colorWithSRGBRed:0.96 green:0.68 blue:0.18 alpha:0.92]
        : [[CSTheme danger] colorWithAlphaComponent:0.92];

    NSBezierPath *dashed = [NSBezierPath bezierPath];
    if (self.horizontal) {
        CGFloat midY = floor(NSMidY(self.bounds)) + 0.5;
        [dashed moveToPoint:NSMakePoint(0.0, midY)];
        [dashed lineToPoint:NSMakePoint(NSWidth(self.bounds), midY)];
    } else {
        CGFloat midX = floor(NSMidX(self.bounds)) + 0.5;
        [dashed moveToPoint:NSMakePoint(midX, 0.0)];
        [dashed lineToPoint:NSMakePoint(midX, NSHeight(self.bounds))];
    }
    CGFloat pattern[2] = {6.0, 4.0};
    [dashed setLineDash:pattern count:2 phase:0];
    dashed.lineWidth = 2.0;
    [strokeColor setStroke];
    [dashed stroke];
}

@end

#pragma mark - RecordingControlWindow

@interface RecordingControlWindow ()

@property (nonatomic, strong) NSArray<NSPanel *> *regionBorderWindows;
@property (nonatomic, strong) NSArray<RecordingRegionBorderView *> *regionBorderViews;
@property (nonatomic, strong) NSView *recordingDot;
@property (nonatomic, strong) NSTextField *timerLabel;
@property (nonatomic, strong) NSView *micPill;
@property (nonatomic, strong) NSTextField *micBadgeLabel;
@property (nonatomic, strong) NSView *smoothPill;
@property (nonatomic, strong) NSTextField *smoothBadgeLabel;
@property (nonatomic, strong) NSButton *pauseButton;
@property (nonatomic, strong) NSButton *stopButton;
@property (nonatomic, strong) NSButton *minimizeButton;
@property (nonatomic, strong) NSButton *cancelButton;
@property (nonatomic) BOOL isPausedState;
@property (nonatomic) BOOL isMinimizedHUD;
@property (nonatomic) NSRect expandedHUDFrame;
@property (nonatomic) NSRect targetVisibleFrame;
@property (nonatomic, strong, nullable) NSTimer *liveTimer;
@property (nonatomic) CFTimeInterval recordingStartTime;
@property (nonatomic) CFTimeInterval pauseStartTime;
@property (nonatomic) CFTimeInterval totalPausedDuration;

@end

@implementation RecordingControlWindow

- (instancetype)initWithRecordedScreenRect:(NSRect)screenRect
                          recordMicrophone:(BOOL)recordMicrophone {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSInteger fps = [defaults integerForKey:CSVideoFPSKey];
    if (fps <= 0) fps = 60;
    NSInteger blur = [defaults objectForKey:CSVideoMotionBlurKey] ? [defaults integerForKey:CSVideoMotionBlurKey] : 0;
    BOOL hasBlur = (blur != 0);

    CGFloat hudWidth = 448.0;
    CGFloat hudHeight = 44.0;

    NSScreen *targetScreen = [NSScreen mainScreen];
    for (NSScreen *s in [NSScreen screens]) {
        if (NSIntersectsRect(s.frame, screenRect)) {
            targetScreen = s;
            break;
        }
    }
    NSRect visible = targetScreen != nil ? targetScreen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    _targetVisibleFrame = visible;

    // Place HUD below the recorded region if space allows; otherwise above or inside bottom center
    CGFloat hudX = floor(NSMidX(screenRect) - hudWidth / 2.0);
    hudX = MIN(MAX(hudX, NSMinX(visible) + 12.0), NSMaxX(visible) - hudWidth - 12.0);
    CGFloat hudY = NSMinY(screenRect) - hudHeight - 12.0;
    if (hudY < NSMinY(visible) + 8.0) {
        hudY = NSMaxY(screenRect) + 12.0;
        if (hudY + hudHeight > NSMaxY(visible) - 8.0) {
            hudY = NSMinY(visible) + 20.0;
        }
    }
    _expandedHUDFrame = NSMakeRect(hudX, hudY, hudWidth, hudHeight);

    self = [super initWithContentRect:_expandedHUDFrame
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self == nil) {
        return nil;
    }

    self.floatingPanel = YES;
    self.becomesKeyOnlyIfNeeded = YES;
    self.worksWhenModal = YES;
    self.hidesOnDeactivate = NO;
    self.level = NSStatusWindowLevel;
    self.releasedWhenClosed = NO;
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.movableByWindowBackground = YES;
    self.acceptsMouseMovedEvents = YES;
    self.collectionBehavior = (NSWindowCollectionBehaviorCanJoinAllSpaces |
                               NSWindowCollectionBehaviorFullScreenAuxiliary);

    NSView *hud = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, hudWidth, hudHeight)];
    hud.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    hud.wantsLayer = YES;
    hud.layer.backgroundColor = [[NSColor colorWithSRGBRed:0.078 green:0.078 blue:0.098 alpha:1.0] colorWithAlphaComponent:0.96].CGColor;
    hud.layer.cornerRadius = CSRadiusLarge;
    hud.layer.borderWidth = 1.0;
    hud.layer.borderColor = [[NSColor whiteColor] colorWithAlphaComponent:0.16].CGColor;
    hud.layer.masksToBounds = YES;
    self.contentView = hud;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];

    NSColor *periwinkle = [NSColor colorWithSRGBRed:0.486 green:0.561 blue:0.910 alpha:1.0];

    // Recording indicator dot
    self.recordingDot = [[NSView alloc] initWithFrame:NSMakeRect(14, 17, 10, 10)];
    self.recordingDot.wantsLayer = YES;
    self.recordingDot.layer.cornerRadius = 5.0;
    self.recordingDot.layer.backgroundColor = [CSTheme danger].CGColor;
    [hud addSubview:self.recordingDot];

    // Elapsed time label
    self.timerLabel = [NSTextField labelWithString:@"00:00"];
    self.timerLabel.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightBold];
    self.timerLabel.textColor = [NSColor whiteColor];
    self.timerLabel.frame = NSMakeRect(30, 13, 50, 18);
    [hud addSubview:self.timerLabel];

    // Microphone status chip (SF Symbol + clean text, no emoji)
    NSView *micPill = [[NSView alloc] initWithFrame:NSMakeRect(84, 11, 66, 22)];
    micPill.wantsLayer = YES;
    micPill.layer.cornerRadius = CSRadiusSmall;
    micPill.layer.backgroundColor = [[NSColor whiteColor] colorWithAlphaComponent:0.06].CGColor;
    micPill.layer.borderWidth = 1.0;
    micPill.layer.borderColor = [[NSColor whiteColor] colorWithAlphaComponent:0.10].CGColor;
    self.micPill = micPill;
    [hud addSubview:micPill];

    NSImageView *micIcon = [[NSImageView alloc] initWithFrame:NSMakeRect(6, 5, 12, 12)];
    micIcon.image = [NSImage imageWithSystemSymbolName:(recordMicrophone ? @"mic.fill" : @"mic.slash")
                               accessibilityDescription:@"Microphone"];
    micIcon.contentTintColor = recordMicrophone ? periwinkle : [[NSColor whiteColor] colorWithAlphaComponent:0.64];
    [micPill addSubview:micIcon];

    self.micBadgeLabel = [NSTextField labelWithString:recordMicrophone ? @"Mic" : @"Muted"];
    self.micBadgeLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    self.micBadgeLabel.textColor = recordMicrophone ? [NSColor whiteColor] : [[NSColor whiteColor] colorWithAlphaComponent:0.64];
    self.micBadgeLabel.alignment = NSTextAlignmentLeft;
    self.micBadgeLabel.frame = NSMakeRect(20, 4, 42, 14);
    [micPill addSubview:self.micBadgeLabel];

    // Video FPS & Motion Blur chip (no emoji)
    NSView *smoothPill = [[NSView alloc] initWithFrame:NSMakeRect(156, 11, 74, 22)];
    smoothPill.wantsLayer = YES;
    smoothPill.layer.cornerRadius = CSRadiusSmall;
    smoothPill.layer.backgroundColor = [[NSColor whiteColor] colorWithAlphaComponent:0.06].CGColor;
    smoothPill.layer.borderWidth = 1.0;
    smoothPill.layer.borderColor = [[NSColor whiteColor] colorWithAlphaComponent:0.10].CGColor;
    smoothPill.toolTip = [NSString stringWithFormat:@"Recording at %ld fps with %@motion blur", (long)fps, hasBlur ? @"" : @"no "];
    self.smoothPill = smoothPill;
    [hud addSubview:smoothPill];

    NSString *smoothText = hasBlur ? [NSString stringWithFormat:@"%ldfps Blur", (long)fps] : [NSString stringWithFormat:@"%ld fps", (long)fps];
    self.smoothBadgeLabel = [NSTextField labelWithString:smoothText];
    self.smoothBadgeLabel.font = [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightMedium];
    self.smoothBadgeLabel.textColor = hasBlur ? periwinkle : [NSColor whiteColor];
    self.smoothBadgeLabel.alignment = NSTextAlignmentCenter;
    self.smoothBadgeLabel.frame = NSMakeRect(4, 4, 66, 14);
    [smoothPill addSubview:self.smoothBadgeLabel];

    // Pause / Resume button
    self.pauseButton = [NSButton buttonWithTitle:@"Pause" target:self action:@selector(pauseResumeClicked:)];
    self.pauseButton.bezelStyle = NSBezelStyleRounded;
    self.pauseButton.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightSemibold];
    NSImage *pauseImg = [NSImage imageWithSystemSymbolName:@"pause.fill" accessibilityDescription:@"Pause"];
    if (pauseImg != nil) {
        self.pauseButton.image = pauseImg;
        self.pauseButton.imagePosition = NSImageLeading;
    }
    self.pauseButton.frame = NSMakeRect(236, 8, 72, 28);
    self.pauseButton.toolTip = @"Pause or resume recording";
    [hud addSubview:self.pauseButton];

    // Stop button
    self.stopButton = [NSButton buttonWithTitle:@"Stop" target:self action:@selector(stopClicked:)];
    self.stopButton.bezelStyle = NSBezelStyleRounded;
    self.stopButton.bezelColor = [CSTheme danger];
    self.stopButton.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightBold];
    self.stopButton.toolTip = @"Stop recording and open preview to save (⌘S) or copy";
    NSImage *stopImg = [NSImage imageWithSystemSymbolName:@"stop.fill" accessibilityDescription:@"Stop"];
    if (stopImg != nil) {
        self.stopButton.image = stopImg;
        self.stopButton.imagePosition = NSImageLeading;
    }
    self.stopButton.frame = NSMakeRect(312, 8, 66, 28);
    [hud addSubview:self.stopButton];

    // Minimize / Tuck out of the way button
    self.minimizeButton = [NSButton buttonWithTitle:@"" target:self action:@selector(minimizeHUDClicked:)];
    self.minimizeButton.bezelStyle = NSBezelStyleRounded;
    self.minimizeButton.toolTip = @"Minimize recording controls to corner";
    NSImage *minusImg = [NSImage imageWithSystemSymbolName:@"minus" accessibilityDescription:@"Minimize recording controls"];
    if (minusImg != nil) {
        self.minimizeButton.image = minusImg;
    } else {
        self.minimizeButton.title = @"—";
    }
    self.minimizeButton.frame = NSMakeRect(382, 8, 26, 28);
    [hud addSubview:self.minimizeButton];

    // Cancel / Discard button
    self.cancelButton = [NSButton buttonWithTitle:@"" target:self action:@selector(cancelClicked:)];
    self.cancelButton.bezelStyle = NSBezelStyleRounded;
    self.cancelButton.toolTip = @"Cancel and discard recording";
    NSImage *xmark = [NSImage imageWithSystemSymbolName:@"xmark" accessibilityDescription:@"Cancel recording"];
    if (xmark != nil) {
        self.cancelButton.image = xmark;
    } else {
        self.cancelButton.title = @"✕";
    }
    self.cancelButton.frame = NSMakeRect(410, 8, 26, 28);
    [hud addSubview:self.cancelButton];

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:micPill
                 title:@"Microphone Status"
              shortcut:@"M"
           explanation:@"Shows whether microphone audio is included in this screen recording."];
    [tips registerView:smoothPill
                 title:@"Recording Quality"
              shortcut:nil
           explanation:[NSString stringWithFormat:@"Recording at %ld FPS with %@motion blur.", (long)fps, hasBlur ? @"" : @"no "]];
    [tips registerView:self.pauseButton
                 title:@"Pause / Resume"
              shortcut:nil
           explanation:@"Temporarily pause screen capture and resume cleanly without creating separate clips."];
    [tips registerView:self.stopButton
                 title:@"Stop Recording"
              shortcut:@"⌘⇧2"
           explanation:@"Finish recording and open the Video Studio to cut, crop, and export MP4 or GIF."];
    [tips registerView:self.minimizeButton
                 title:@"Tuck Controls"
              shortcut:nil
           explanation:@"Shrink this floating bar to the corner while keeping recording active."];
    [tips registerView:self.cancelButton
                 title:@"Discard Recording"
              shortcut:@"Esc"
           explanation:@"Cancel the current recording and delete the temporary video file."];

    // Create 4 thin click-through edge strip panels around screenRect (avoids full-screen transparent IOSurface)
    CGFloat pad = 4.0;
    NSRect stripRects[4] = {
        NSMakeRect(NSMinX(screenRect) - pad, NSMaxY(screenRect), NSWidth(screenRect) + pad * 2.0, pad),
        NSMakeRect(NSMinX(screenRect) - pad, NSMinY(screenRect) - pad, NSWidth(screenRect) + pad * 2.0, pad),
        NSMakeRect(NSMinX(screenRect) - pad, NSMinY(screenRect), pad, NSHeight(screenRect)),
        NSMakeRect(NSMaxX(screenRect), NSMinY(screenRect), pad, NSHeight(screenRect))
    };
    BOOL stripHoriz[4] = { YES, YES, NO, NO };
    NSMutableArray<NSPanel *> *borderWins = [NSMutableArray arrayWithCapacity:4];
    NSMutableArray<RecordingRegionBorderView *> *borderViews = [NSMutableArray arrayWithCapacity:4];
    for (int i = 0; i < 4; i++) {
        NSRect sr = stripRects[i];
        if (sr.size.width <= 0 || sr.size.height <= 0) {
            continue;
        }
        NSPanel *stripWin = [[NSPanel alloc] initWithContentRect:sr
                                                       styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        stripWin.floatingPanel = YES;
        stripWin.level = NSStatusWindowLevel - 1;
        stripWin.releasedWhenClosed = NO;
        stripWin.opaque = NO;
        stripWin.backgroundColor = [NSColor clearColor];
        stripWin.hasShadow = NO;
        stripWin.ignoresMouseEvents = YES;
        stripWin.hidesOnDeactivate = NO;
        stripWin.collectionBehavior = (NSWindowCollectionBehaviorCanJoinAllSpaces |
                                       NSWindowCollectionBehaviorFullScreenAuxiliary |
                                       NSWindowCollectionBehaviorStationary |
                                       NSWindowCollectionBehaviorIgnoresCycle);
        RecordingRegionBorderView *bv = [[RecordingRegionBorderView alloc] initWithFrame:NSMakeRect(0, 0, sr.size.width, sr.size.height)];
        bv.horizontal = stripHoriz[i];
        stripWin.contentView = bv;
        [borderWins addObject:stripWin];
        [borderViews addObject:bv];
    }
    self.regionBorderWindows = borderWins;
    self.regionBorderViews = borderViews;

    _recordingStartTime = CACurrentMediaTime();
    _pauseStartTime = 0.0;
    _totalPausedDuration = 0.0;

    __weak typeof(self) weakSelf = self;
    self.liveTimer = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer * _Nonnull t) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil) {
            [t invalidate];
            return;
        }
        [strongSelf tickLiveTimer];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.liveTimer forMode:NSRunLoopCommonModes];

    for (NSPanel *stripWin in self.regionBorderWindows) {
        [stripWin orderFrontRegardless];
    }
    [self orderFrontRegardless];

    return self;
}

- (void)dealloc {
    [_liveTimer invalidate];
    _liveTimer = nil;
}

- (CGWindowID)lowestOverlayWindowID {
    NSPanel *first = self.regionBorderWindows.firstObject;
    if (first != nil && first.windowNumber > 0) {
        return (CGWindowID)first.windowNumber;
    }
    if (self.windowNumber > 0) {
        return (CGWindowID)self.windowNumber;
    }
    return kCGNullWindowID;
}

- (void)tickLiveTimer {
    if (self.isPausedState) {
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    NSTimeInterval elapsed = MAX(0.0, (now - self.recordingStartTime) - self.totalPausedDuration);
    [self updateDisplayWithElapsed:elapsed];
}

- (void)updateDisplayWithElapsed:(NSTimeInterval)elapsed {
    NSInteger totalSeconds = (NSInteger)floor(MAX(0.0, elapsed));
    NSInteger mins = totalSeconds / 60;
    NSInteger secs = totalSeconds % 60;
    self.timerLabel.stringValue = [NSString stringWithFormat:@"%02ld:%02ld", (long)mins, (long)secs];
    if (self.onTimerTick != nil) {
        self.onTimerTick(elapsed);
    }
}

- (void)updateElapsedSeconds:(NSTimeInterval)elapsed {
    if (elapsed > 0.0) {
        CFTimeInterval expectedStart = CACurrentMediaTime() - elapsed - self.totalPausedDuration;
        if (fabs(expectedStart - self.recordingStartTime) > 0.25) {
            self.recordingStartTime = expectedStart;
        }
    }
    [self updateDisplayWithElapsed:elapsed];
}

- (void)setPaused:(BOOL)paused {
    if (self.isPausedState == paused) {
        return;
    }
    self.isPausedState = paused;
    if (paused) {
        self.pauseStartTime = CACurrentMediaTime();
    } else {
        if (self.pauseStartTime > 0.0) {
            self.totalPausedDuration += MAX(0.0, CACurrentMediaTime() - self.pauseStartTime);
            self.pauseStartTime = 0.0;
        }
    }
    self.recordingDot.layer.backgroundColor = (paused
        ? [NSColor colorWithSRGBRed:0.96 green:0.68 blue:0.18 alpha:1.0]
        : [CSTheme danger]).CGColor;
    self.pauseButton.title = paused ? @"Resume" : @"Pause";
    NSString *sym = paused ? @"play.fill" : @"pause.fill";
    NSImage *img = [NSImage imageWithSystemSymbolName:sym accessibilityDescription:self.pauseButton.title];
    if (img != nil) {
        self.pauseButton.image = img;
    }
    for (RecordingRegionBorderView *bv in self.regionBorderViews) {
        bv.paused = paused;
        [bv setNeedsDisplay:YES];
    }
}

- (void)pauseResumeClicked:(id)sender {
    if (self.onPauseResume != nil) {
        self.onPauseResume();
    }
}

- (void)stopClicked:(id)sender {
    if (self.onStop != nil) {
        self.onStop();
    }
}

- (void)cancelClicked:(id)sender {
    if (self.onCancel != nil) {
        self.onCancel();
    }
}

- (void)minimizeHUDClicked:(id)sender {
    self.isMinimizedHUD = !self.isMinimizedHUD;
    if (self.isMinimizedHUD) {
        self.expandedHUDFrame = self.frame;
        self.micPill.hidden = YES;
        self.smoothPill.hidden = YES;
        self.pauseButton.hidden = YES;
        self.stopButton.frame = NSMakeRect(92, 8, 62, 28);
        self.minimizeButton.frame = NSMakeRect(156, 8, 26, 28);
        self.cancelButton.frame = NSMakeRect(184, 8, 26, 28);
        NSImage *expandImg = [NSImage imageWithSystemSymbolName:@"arrow.up.left.and.arrow.down.right" accessibilityDescription:@"Expand recording controls"];
        if (expandImg != nil) {
            self.minimizeButton.image = expandImg;
        } else {
            self.minimizeButton.title = @"+";
        }
        self.minimizeButton.toolTip = @"Expand recording controls";
        for (NSPanel *stripWin in self.regionBorderWindows) {
            stripWin.alphaValue = 0.0;
        }
        CGFloat miniW = 220.0;
        CGFloat miniH = 44.0;
        CGFloat cornerX = NSMaxX(self.targetVisibleFrame) - miniW - 16.0;
        CGFloat cornerY = NSMinY(self.targetVisibleFrame) + 16.0;
        [self setFrame:NSMakeRect(cornerX, cornerY, miniW, miniH) display:YES animate:YES];
    } else {
        self.micPill.hidden = NO;
        self.smoothPill.hidden = NO;
        self.pauseButton.hidden = NO;
        self.stopButton.frame = NSMakeRect(312, 8, 66, 28);
        self.minimizeButton.frame = NSMakeRect(382, 8, 26, 28);
        self.cancelButton.frame = NSMakeRect(410, 8, 26, 28);
        NSImage *minusImg = [NSImage imageWithSystemSymbolName:@"minus" accessibilityDescription:@"Minimize recording controls"];
        if (minusImg != nil) {
            self.minimizeButton.image = minusImg;
        } else {
            self.minimizeButton.title = @"—";
        }
        self.minimizeButton.toolTip = @"Minimize recording controls to corner";
        for (NSPanel *stripWin in self.regionBorderWindows) {
            stripWin.alphaValue = 1.0;
        }
        [self setFrame:self.expandedHUDFrame display:YES animate:YES];
    }
}

- (void)cancelOperation:(id)sender {
    [self cancelClicked:sender];
}

- (void)dismissAllOverlays {
    [[CSHoverTooltipManager sharedManager] cancelHover];
    if (self.liveTimer != nil) {
        [self.liveTimer invalidate];
        self.liveTimer = nil;
    }
    self.onTimerTick = nil;
    self.onPauseResume = nil;
    self.onStop = nil;
    self.onCancel = nil;
    for (NSPanel *stripWin in self.regionBorderWindows) {
        [stripWin orderOut:nil];
        stripWin.contentView = [[NSView alloc] initWithFrame:NSZeroRect];
        [stripWin close];
    }
    self.regionBorderWindows = @[];
    self.regionBorderViews = @[];
    [self orderOut:nil];
    self.contentView = [[NSView alloc] initWithFrame:NSZeroRect];
    [self close];
    malloc_zone_pressure_relief(NULL, 0);
}

@end
