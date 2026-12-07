#import "SelectionWindow.h"
#import "ScreenshotCapture.h"
#import "CSTheme.h"
#import "CSHoverTooltip.h"
#import <QuartzCore/QuartzCore.h>
#import <malloc/malloc.h>

#pragma mark - Small Localized Overlay Subviews (Tiny RAM Footprint)

@interface CSSelectionControlBarView : NSView
@property (nonatomic) CSCaptureMode captureMode;
@property (nonatomic) BOOL recordMicrophone;
@property (nonatomic) BOOL motionBlurEnabled;
@property (nonatomic, copy, nullable) void (^onSelectMode)(CSCaptureMode mode);
@property (nonatomic, copy, nullable) void (^onToggleMic)(void);
@property (nonatomic, copy, nullable) void (^onToggleBlur)(void);
@property (nonatomic, copy, nullable) void (^onFullScreen)(void);
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@end

@implementation CSSelectionControlBarView {
    NSRect _screenshotPillRect;
    NSRect _videoPillRect;
    NSRect _micPillRect;
    NSRect _motionBlurPillRect;
    NSRect _fullScreenPillRect;
    NSRect _cancelPillRect;
    NSTrackingArea *_pillTrackingArea;
}

+ (CGFloat)preferredWidthForMode:(CSCaptureMode)mode {
    return (mode == CSCaptureModeVideo) ? 618.0 : 516.0;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
    }
    return self;
}

- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:[NSCursor arrowCursor]];
}

- (void)cursorUpdate:(NSEvent *)event {
    [[NSCursor arrowCursor] set];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_pillTrackingArea != nil) {
        [self removeTrackingArea:_pillTrackingArea];
    }
    _pillTrackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                     options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                                              NSTrackingActiveAlways | NSTrackingInVisibleRect |
                                                              NSTrackingCursorUpdate)
                                                       owner:self
                                                    userInfo:nil];
    [self addTrackingArea:_pillTrackingArea];
}

- (void)mouseMoved:(NSEvent *)event {
    if (self.window == nil) return;
    [self updatePillRects];
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];

    NSRect pillRect = NSZeroRect;
    NSString *ident = nil, *title = nil, *shortcut = nil, *explanation = nil;

    if (NSPointInRect(point, _screenshotPillRect)) {
        pillRect = _screenshotPillRect;
        ident = @"sel.screenshot";
        title = @"Screenshot Mode";
        shortcut = @"S / 1";
        explanation = @"Freeze the screen (including open menus) and drag to capture and annotate an image.";
    } else if (NSPointInRect(point, _videoPillRect)) {
        pillRect = _videoPillRect;
        ident = @"sel.video";
        title = @"Video Recording Mode";
        shortcut = @"V / 2";
        explanation = @"Drag an area to record smooth 60 FPS MP4 video, then cut and crop in the Video Studio.";
    } else if (NSPointInRect(point, _micPillRect)) {
        pillRect = _micPillRect;
        ident = @"sel.mic";
        title = @"Microphone Audio";
        shortcut = @"M";
        explanation = @"Include your microphone voiceover when recording screen video.";
    } else if (self.captureMode == CSCaptureModeVideo && NSPointInRect(point, _motionBlurPillRect)) {
        pillRect = _motionBlurPillRect;
        ident = @"sel.blur";
        title = @"Motion Blur";
        shortcut = @"B";
        explanation = @"Toggle subtle shutter motion blur on local cursor/UI movement during video capture.";
    } else if (NSPointInRect(point, _fullScreenPillRect)) {
        pillRect = _fullScreenPillRect;
        ident = @"sel.fullscreen";
        title = @"Capture Full Screen";
        shortcut = @"F / ↵";
        explanation = @"Immediately capture or start recording the entire active display.";
    } else if (NSPointInRect(point, _cancelPillRect)) {
        pillRect = _cancelPillRect;
        ident = @"sel.cancel";
        title = @"Cancel Capture";
        shortcut = @"Esc";
        explanation = @"Dismiss the selection overlay and return to your desktop.";
    }

    if (ident != nil) {
        NSRect winRect = [self convertRect:pillRect toView:nil];
        NSRect scrRect = [self.window convertRectToScreen:winRect];
        [[CSHoverTooltipManager sharedManager] hoverRegionWithIdentifier:ident
                                                              screenRect:scrRect
                                                                inWindow:self.window
                                                                   title:title
                                                                shortcut:shortcut
                                                             explanation:explanation];
    } else {
        [[CSHoverTooltipManager sharedManager] cancelHover];
    }
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    [[CSHoverTooltipManager sharedManager] cancelHover];
}

- (void)updatePillRects {
    BOOL isVideo = (self.captureMode == CSCaptureModeVideo);
    CGFloat barHeight = NSHeight(self.bounds);
    CGFloat pad = 5.0;
    CGFloat pillH = barHeight - pad * 2.0;
    CGFloat x = pad;
    _screenshotPillRect = NSMakeRect(x, pad, 108.0, pillH);
    x += 108.0 + 4.0;
    _videoPillRect = NSMakeRect(x, pad, 96.0, pillH);
    x += 96.0 + 8.0;
    _micPillRect = NSMakeRect(x, pad, 96.0, pillH);
    x += 96.0 + 6.0;
    if (isVideo) {
        _motionBlurPillRect = NSMakeRect(x, pad, 96.0, pillH);
        x += 96.0 + 6.0;
    } else {
        _motionBlurPillRect = NSZeroRect;
    }
    _fullScreenPillRect = NSMakeRect(x, pad, 98.0, pillH);
    x += 98.0 + 6.0;
    _cancelPillRect = NSMakeRect(x, pad, 82.0, pillH);
}

- (void)mouseDown:(NSEvent *)event {
    [[CSHoverTooltipManager sharedManager] cancelHover];
    [self updatePillRects];
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(point, _screenshotPillRect)) {
        if (self.onSelectMode) { self.onSelectMode(CSCaptureModeScreenshot); }
    } else if (NSPointInRect(point, _videoPillRect)) {
        if (self.onSelectMode) { self.onSelectMode(CSCaptureModeVideo); }
    } else if (NSPointInRect(point, _micPillRect)) {
        if (self.onToggleMic) { self.onToggleMic(); }
    } else if (self.captureMode == CSCaptureModeVideo && NSPointInRect(point, _motionBlurPillRect)) {
        if (self.onToggleBlur) { self.onToggleBlur(); }
    } else if (NSPointInRect(point, _fullScreenPillRect)) {
        if (self.onFullScreen) { self.onFullScreen(); }
    } else if (NSPointInRect(point, _cancelPillRect)) {
        if (self.onCancel) { self.onCancel(); }
    }
}

- (void)mouseDragged:(NSEvent *)event {}
- (void)mouseUp:(NSEvent *)event {}

- (void)drawPill:(NSRect)rect
           label:(NSString *)label
        selected:(BOOL)selected
     accentColor:(NSColor *)accentColor {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect
                                                         xRadius:rect.size.height / 2.0
                                                         yRadius:rect.size.height / 2.0];
    if (selected) {
        [[accentColor colorWithAlphaComponent:0.28] setFill];
        [path fill];
        [[accentColor colorWithAlphaComponent:0.9] setStroke];
        path.lineWidth = 1.25;
        [path stroke];
    } else {
        [[[NSColor whiteColor] colorWithAlphaComponent:0.06] setFill];
        [path fill];
        [[[NSColor whiteColor] colorWithAlphaComponent:0.14] setStroke];
        path.lineWidth = 1.0;
        [path stroke];
    }

    NSDictionary *attrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:11.5 weight:selected ? NSFontWeightSemibold : NSFontWeightMedium],
        NSForegroundColorAttributeName: selected ? [NSColor whiteColor] : [[NSColor whiteColor] colorWithAlphaComponent:0.78]
    };
    NSSize sz = [label sizeWithAttributes:attrs];
    NSPoint pt = NSMakePoint(NSMidX(rect) - sz.width / 2.0, NSMidY(rect) - sz.height / 2.0);
    [label drawAtPoint:pt withAttributes:attrs];
}

- (void)drawRect:(NSRect)dirtyRect {
    [self updatePillRects];
    NSColor *modeAccent = (self.captureMode == CSCaptureModeVideo) ? [CSTheme danger] : [CSTheme accent];
    NSRect barRect = NSInsetRect(self.bounds, 1.0, 1.0);
    NSBezierPath *barPath = [NSBezierPath bezierPathWithRoundedRect:barRect
                                                            xRadius:barRect.size.height / 2.0
                                                            yRadius:barRect.size.height / 2.0];
    [[[NSColor colorWithSRGBRed:0.08 green:0.09 blue:0.12 alpha:1.0] colorWithAlphaComponent:0.92] setFill];
    [barPath fill];
    barPath.lineWidth = 1.0;
    [[modeAccent colorWithAlphaComponent:0.55] setStroke];
    [barPath stroke];

    [self drawPill:_screenshotPillRect
             label:@"📷 Screenshot"
          selected:(self.captureMode == CSCaptureModeScreenshot)
       accentColor:[CSTheme accent]];

    [self drawPill:_videoPillRect
             label:@"🎥 Video"
          selected:(self.captureMode == CSCaptureModeVideo)
       accentColor:[CSTheme danger]];

    [self drawPill:_micPillRect
             label:self.recordMicrophone ? @"🎙 Mic: On" : @"🔇 Mic: Off"
          selected:self.recordMicrophone
       accentColor:[CSTheme accent]];

    if (self.captureMode == CSCaptureModeVideo && !NSIsEmptyRect(_motionBlurPillRect)) {
        [self drawPill:_motionBlurPillRect
                 label:self.motionBlurEnabled ? @"✨ Blur: On" : @"✨ Blur: Off"
              selected:self.motionBlurEnabled
           accentColor:[CSTheme accent]];
    }

    [self drawPill:_fullScreenPillRect
             label:@"🖥 Full Screen"
          selected:NO
       accentColor:modeAccent];

    [self drawPill:_cancelPillRect
             label:@"✕ Cancel"
          selected:YES
       accentColor:[CSTheme danger]];
}

@end

@interface CSSelectionInstructionView : NSView
@property (nonatomic) CSCaptureMode captureMode;
- (NSSize)preferredSize;
@end

@implementation CSSelectionInstructionView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
    }
    return self;
}

- (NSView *)hitTest:(NSPoint)point {
    return nil;
}

- (void)stringsForTitle:(NSString **)outTitle subtitle:(NSString **)outSubtitle {
    BOOL isVideo = (self.captureMode == CSCaptureModeVideo);
    if (outTitle) {
        *outTitle = isVideo ? @"Drag to record video of an area" : @"Drag to capture an area";
    }
    if (outSubtitle) {
        *outSubtitle = isVideo
            ? @"Release to start recording  ·  M toggles Mic  ·  Tab switches mode  ·  Click ✕ Cancel or press Esc"
            : @"Release to annotate  ·  Tab switches to Video  ·  Click ✕ Cancel or press Esc";
    }
}

- (NSSize)preferredSize {
    NSString *title = nil, *subtitle = nil;
    [self stringsForTitle:&title subtitle:&subtitle];
    NSSize ts = [title sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold]}];
    NSSize ss = [subtitle sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium]}];
    return NSMakeSize(ceil(MAX(ts.width, ss.width) + 64.0), ceil(ts.height + ss.height + 38.0));
}

- (void)drawRect:(NSRect)dirtyRect {
    NSString *title = nil, *subtitle = nil;
    [self stringsForTitle:&title subtitle:&subtitle];
    NSDictionary *titleAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [NSColor whiteColor]
    };
    NSDictionary *subAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [[NSColor whiteColor] colorWithAlphaComponent:0.78]
    };
    NSSize ts = [title sizeWithAttributes:titleAttrs];
    NSSize ss = [subtitle sizeWithAttributes:subAttrs];
    NSRect box = NSInsetRect(self.bounds, 1.0, 1.0);
    NSBezierPath *boxPath = [NSBezierPath bezierPathWithRoundedRect:box xRadius:16.0 yRadius:16.0];
    [[[NSColor colorWithSRGBRed:0.08 green:0.09 blue:0.12 alpha:1.0] colorWithAlphaComponent:0.86] setFill];
    [boxPath fill];
    NSColor *modeAccent = (self.captureMode == CSCaptureModeVideo) ? [CSTheme danger] : [CSTheme accent];
    boxPath.lineWidth = 1.2;
    [[modeAccent colorWithAlphaComponent:0.65] setStroke];
    [boxPath stroke];

    CGFloat cx = NSMidX(self.bounds);
    CGFloat cy = NSMidY(self.bounds);
    [title drawAtPoint:NSMakePoint(cx - ts.width / 2.0, cy + 6.0) withAttributes:titleAttrs];
    [subtitle drawAtPoint:NSMakePoint(cx - ss.width / 2.0, cy - 22.0) withAttributes:subAttrs];
}

@end

@interface CSSelectionBadgeView : NSView
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) NSColor *accentColor;
@property (nonatomic) BOOL coordinateStyle;
- (NSSize)preferredSize;
@end

@implementation CSSelectionBadgeView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
        _text = @"";
        _accentColor = [CSTheme accent];
    }
    return self;
}

- (NSView *)hitTest:(NSPoint)point {
    return nil;
}

- (NSDictionary *)attributes {
    return @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:(self.coordinateStyle ? 10.5 : 11.5)
                                                             weight:(self.coordinateStyle ? NSFontWeightMedium : NSFontWeightSemibold)],
        NSForegroundColorAttributeName: self.coordinateStyle
            ? [[NSColor whiteColor] colorWithAlphaComponent:0.9]
            : [NSColor whiteColor]
    };
}

- (NSSize)preferredSize {
    NSSize sz = [self.text sizeWithAttributes:[self attributes]];
    if (self.coordinateStyle) {
        return NSMakeSize(ceil(sz.width + 12.0), ceil(sz.height + 6.0));
    }
    return NSMakeSize(ceil(sz.width + 16.0), ceil(sz.height + 8.0));
}

- (void)drawRect:(NSRect)dirtyRect {
    NSRect bgRect = NSInsetRect(self.bounds, 0.5, 0.5);
    CGFloat radius = self.coordinateStyle ? 5.0 : 7.0;
    NSBezierPath *bg = [NSBezierPath bezierPathWithRoundedRect:bgRect xRadius:radius yRadius:radius];
    if (self.coordinateStyle) {
        [[[NSColor blackColor] colorWithAlphaComponent:0.72] setFill];
        [bg fill];
        [self.text drawAtPoint:NSMakePoint(6.0, 3.0) withAttributes:[self attributes]];
    } else {
        [[[NSColor colorWithSRGBRed:0.08 green:0.09 blue:0.12 alpha:1.0] colorWithAlphaComponent:0.86] setFill];
        [bg fill];
        [[self.accentColor colorWithAlphaComponent:0.75] setStroke];
        bg.lineWidth = 1.0;
        [bg stroke];
        [self.text drawAtPoint:NSMakePoint(8.0, 4.0) withAttributes:[self attributes]];
    }
}

@end

#pragma mark - SelectionView (Zero Full-Screen IOSurface via CALayers)

@interface SelectionView : NSView

@property (nonatomic) CSCaptureMode captureMode;
@property (nonatomic) BOOL recordMicrophone;
@property (nonatomic) BOOL motionBlurEnabled;
@property (nonatomic, copy, nullable) SelectionCompletionBlock completion;
@property (nonatomic, copy, nullable) SelectionModeCompletionBlock modeCompletion;
@property (nonatomic, copy, nullable) SelectionScreenshotCompletionBlock screenshotCompletion;
@property (nonatomic, copy, nullable) SelectionCancelBlock cancelHandler;

- (void)setFrozenScreenSnapshots:(nullable NSDictionary<NSValue *, id> *)snapshots;
- (void)releaseFrozenSnapshots;
- (void)triggerFullScreenOnActiveScreen;
- (void)tearDown;

@end

@implementation SelectionView {
    NSPoint _startPoint;
    NSRect _selectionRect;
    NSPoint _mousePoint;
    BOOL _hasMousePoint;
    BOOL _mouseDown;
    NSTrackingArea *_trackingArea;

    NSDictionary<NSValue *, id> *_frozenSnapshots;
    CALayer *_backdropContainerLayer;
    NSMutableArray<CALayer *> *_backdropLayers;

    CALayer *_dimTopLayer;
    CALayer *_dimBottomLayer;
    CALayer *_dimLeftLayer;
    CALayer *_dimRightLayer;

    CALayer *_borderLayers[4];
    CALayer *_innerBorderLayers[4];
    CALayer *_gridLayers[4];
    CALayer *_cornerLayers[4];

    CALayer *_crossHLayer;
    CALayer *_crossVLayer;
    CALayer *_crossCenterHLayer;
    CALayer *_crossCenterVLayer;

    CSSelectionControlBarView *_controlBarView;
    CSSelectionInstructionView *_instructionView;
    CSSelectionBadgeView *_dimensionBadgeView;
    CSSelectionBadgeView *_coordBadgeView;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawNever;
        _backdropLayers = [NSMutableArray array];
        [self buildOverlayLayersAndSubviews];
    }
    return self;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (void)buildOverlayLayersAndSubviews {
    CALayer *root = self.layer;
    if (root == nil) {
        root = [CALayer layer];
        self.layer = root;
    }

    _backdropContainerLayer = [CALayer layer];
    [root addSublayer:_backdropContainerLayer];

    CGColorRef dimCG = [[NSColor blackColor] colorWithAlphaComponent:[CSTheme selectionDimAlpha]].CGColor;
    _dimTopLayer = [self solidLayerWithColor:dimCG];
    _dimBottomLayer = [self solidLayerWithColor:dimCG];
    _dimLeftLayer = [self solidLayerWithColor:dimCG];
    _dimRightLayer = [self solidLayerWithColor:dimCG];
    for (CALayer *l in @[_dimTopLayer, _dimBottomLayer, _dimLeftLayer, _dimRightLayer]) {
        [root addSublayer:l];
    }

    for (int i = 0; i < 4; i++) {
        _gridLayers[i] = [self solidLayerWithColor:[[NSColor whiteColor] colorWithAlphaComponent:0.22].CGColor];
        _gridLayers[i].hidden = YES;
        [root addSublayer:_gridLayers[i]];
    }

    for (int i = 0; i < 4; i++) {
        _borderLayers[i] = [self solidLayerWithColor:[CSTheme accent].CGColor];
        _borderLayers[i].hidden = YES;
        [root addSublayer:_borderLayers[i]];

        _innerBorderLayers[i] = [self solidLayerWithColor:[[NSColor whiteColor] colorWithAlphaComponent:0.88].CGColor];
        _innerBorderLayers[i].hidden = YES;
        [root addSublayer:_innerBorderLayers[i]];
    }

    for (int i = 0; i < 4; i++) {
        CALayer *corner = [CALayer layer];
        corner.cornerRadius = 5.0;
        corner.borderWidth = 1.8;
        corner.borderColor = [NSColor whiteColor].CGColor;
        corner.backgroundColor = [CSTheme accent].CGColor;
        corner.hidden = YES;
        _cornerLayers[i] = corner;
        [root addSublayer:corner];
    }

    _crossHLayer = [self solidLayerWithColor:[[CSTheme accent] colorWithAlphaComponent:0.32].CGColor];
    _crossVLayer = [self solidLayerWithColor:[[CSTheme accent] colorWithAlphaComponent:0.32].CGColor];
    _crossCenterHLayer = [self solidLayerWithColor:[[NSColor whiteColor] colorWithAlphaComponent:0.88].CGColor];
    _crossCenterVLayer = [self solidLayerWithColor:[[NSColor whiteColor] colorWithAlphaComponent:0.88].CGColor];
    for (CALayer *l in @[_crossHLayer, _crossVLayer, _crossCenterHLayer, _crossCenterVLayer]) {
        l.hidden = YES;
        [root addSublayer:l];
    }

    _instructionView = [[CSSelectionInstructionView alloc] initWithFrame:NSZeroRect];
    [self addSubview:_instructionView];

    _dimensionBadgeView = [[CSSelectionBadgeView alloc] initWithFrame:NSZeroRect];
    _dimensionBadgeView.hidden = YES;
    [self addSubview:_dimensionBadgeView];

    _coordBadgeView = [[CSSelectionBadgeView alloc] initWithFrame:NSZeroRect];
    _coordBadgeView.coordinateStyle = YES;
    _coordBadgeView.hidden = YES;
    [self addSubview:_coordBadgeView];

    _controlBarView = [[CSSelectionControlBarView alloc] initWithFrame:NSZeroRect];
    __weak typeof(self) weakSelf = self;
    _controlBarView.onSelectMode = ^(CSCaptureMode mode) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil) return;
        if ([strongSelf.window isKindOfClass:[SelectionWindow class]]) {
            ((SelectionWindow *)strongSelf.window).captureMode = mode;
        } else {
            strongSelf.captureMode = mode;
        }
    };
    _controlBarView.onToggleMic = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil) return;
        BOOL nextMic = !strongSelf.recordMicrophone;
        if ([strongSelf.window isKindOfClass:[SelectionWindow class]]) {
            SelectionWindow *w = (SelectionWindow *)strongSelf.window;
            w.recordMicrophone = nextMic;
            w.captureMode = CSCaptureModeVideo;
        } else {
            strongSelf.recordMicrophone = nextMic;
            strongSelf.captureMode = CSCaptureModeVideo;
        }
    };
    _controlBarView.onToggleBlur = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil) return;
        BOOL nextBlur = !strongSelf.motionBlurEnabled;
        [[NSUserDefaults standardUserDefaults] setInteger:(nextBlur ? 1 : 0) forKey:@"CSVideoMotionBlur"];
        if ([strongSelf.window isKindOfClass:[SelectionWindow class]]) {
            ((SelectionWindow *)strongSelf.window).motionBlurEnabled = nextBlur;
        } else {
            strongSelf.motionBlurEnabled = nextBlur;
        }
    };
    _controlBarView.onFullScreen = ^{
        [weakSelf triggerFullScreenOnActiveScreen];
    };
    _controlBarView.onCancel = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil) return;
        if (strongSelf.cancelHandler != nil) {
            SelectionCancelBlock cancel = strongSelf.cancelHandler;
            strongSelf.cancelHandler = nil;
            cancel();
        }
        [strongSelf.window orderOut:nil];
        [strongSelf.window close];
    };
    [self addSubview:_controlBarView];
}

- (CALayer *)solidLayerWithColor:(CGColorRef)color {
    CALayer *layer = [CALayer layer];
    layer.backgroundColor = color;
    return layer;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea != nil) {
        [self removeTrackingArea:_trackingArea];
    }
    _trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                 options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                                          NSTrackingActiveAlways | NSTrackingInVisibleRect |
                                                          NSTrackingCursorUpdate)
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:[NSCursor crosshairCursor]];
}

- (void)cursorUpdate:(NSEvent *)event {
    [[NSCursor crosshairCursor] set];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (self.window != nil) {
        [self rebuildBackdropLayers];
        [self updateOverlayLayout];
    }
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self rebuildBackdropLayers];
    [self updateOverlayLayout];
}

- (void)setCaptureMode:(CSCaptureMode)captureMode {
    _captureMode = captureMode;
    _controlBarView.captureMode = captureMode;
    _instructionView.captureMode = captureMode;
    [_controlBarView setNeedsDisplay:YES];
    [_instructionView setNeedsDisplay:YES];
    [self updateOverlayLayout];
}

- (void)setRecordMicrophone:(BOOL)recordMicrophone {
    _recordMicrophone = recordMicrophone;
    _controlBarView.recordMicrophone = recordMicrophone;
    [_controlBarView setNeedsDisplay:YES];
}

- (void)setMotionBlurEnabled:(BOOL)motionBlurEnabled {
    _motionBlurEnabled = motionBlurEnabled;
    _controlBarView.motionBlurEnabled = motionBlurEnabled;
    [_controlBarView setNeedsDisplay:YES];
}

- (void)setFrozenScreenSnapshots:(nullable NSDictionary<NSValue *, id> *)snapshots {
    _frozenSnapshots = [snapshots copy];
    [self rebuildBackdropLayers];
}

- (void)releaseFrozenSnapshots {
    _frozenSnapshots = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (CALayer *layer in _backdropLayers) {
        layer.contents = nil;
        [layer removeFromSuperlayer];
    }
    [_backdropLayers removeAllObjects];
    [CATransaction commit];
}

- (void)rebuildBackdropLayers {
    if (_backdropContainerLayer == nil) {
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (CALayer *layer in _backdropLayers) {
        layer.contents = nil;
        [layer removeFromSuperlayer];
    }
    [_backdropLayers removeAllObjects];

    _backdropContainerLayer.frame = self.bounds;
    if (_frozenSnapshots.count > 0 && self.window != nil) {
        for (NSValue *rectVal in _frozenSnapshots) {
            id imgObj = _frozenSnapshots[rectVal];
            NSRect screenFrame = rectVal.rectValue;
            NSRect inWin = [self.window convertRectFromScreen:screenFrame];
            NSRect inView = [self convertRect:inWin fromView:nil];
            CALayer *layer = [CALayer layer];
            layer.frame = inView;
            layer.contents = imgObj;
            layer.contentsGravity = kCAGravityResize;
            [_backdropContainerLayer addSublayer:layer];
            [_backdropLayers addObject:layer];
        }
    }
    [CATransaction commit];
}

- (NSRect)activeScreenFrameInView {
    NSRect targetScreenFrame = self.bounds;
    NSPoint mouseScreen = [NSEvent mouseLocation];
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect(mouseScreen, screen.frame)) {
            if (self.window != nil) {
                NSRect inWin = [self.window convertRectFromScreen:screen.frame];
                targetScreenFrame = [self convertRect:inWin fromView:nil];
            }
            break;
        }
    }
    return targetScreenFrame;
}

- (NSColor *)activeModeAccentColor {
    return (self.captureMode == CSCaptureModeVideo) ? [CSTheme danger] : [CSTheme accent];
}

- (void)updateOverlayLayout {
    if (NSIsEmptyRect(self.bounds)) {
        return;
    }

    NSRect screenFrame = [self activeScreenFrameInView];
    CGFloat barWidth = [CSSelectionControlBarView preferredWidthForMode:self.captureMode];
    CGFloat barHeight = 42.0;
    CGFloat barX = floor(NSMidX(screenFrame) - barWidth / 2.0);
    CGFloat barY = NSMaxY(screenFrame) - barHeight - 44.0;
    NSRect controlBarRect = NSMakeRect(barX, barY, barWidth, barHeight);
    if (!NSEqualRects(_controlBarView.frame, controlBarRect)) {
        _controlBarView.frame = controlBarRect;
    }

    BOOL hasSelection = _selectionRect.size.width > 0.5 && _selectionRect.size.height > 0.5;
    NSColor *modeAccent = [self activeModeAccentColor];
    CGColorRef accentCG = [modeAccent colorWithAlphaComponent:0.90].CGColor;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    CGFloat width = NSWidth(self.bounds);
    CGFloat height = NSHeight(self.bounds);

    if (!hasSelection) {
        _dimTopLayer.hidden = NO;
        _dimTopLayer.frame = self.bounds;
        _dimBottomLayer.hidden = YES;
        _dimLeftLayer.hidden = YES;
        _dimRightLayer.hidden = YES;

        for (int i = 0; i < 4; i++) {
            _borderLayers[i].hidden = YES;
            _innerBorderLayers[i].hidden = YES;
            _gridLayers[i].hidden = YES;
            _cornerLayers[i].hidden = YES;
        }
        _dimensionBadgeView.hidden = YES;

        NSSize instSize = [_instructionView preferredSize];
        NSRect instFrame = NSMakeRect(floor(NSMidX(screenFrame) - instSize.width / 2.0),
                                      floor(NSMidY(screenFrame) - instSize.height / 2.0),
                                      instSize.width,
                                      instSize.height);
        if (!NSEqualRects(_instructionView.frame, instFrame)) {
            _instructionView.frame = instFrame;
        }
        _instructionView.hidden = NO;
    } else {
        _instructionView.hidden = YES;

        CGFloat minX = NSMinX(_selectionRect);
        CGFloat maxX = NSMaxX(_selectionRect);
        CGFloat minY = NSMinY(_selectionRect);
        CGFloat maxY = NSMaxY(_selectionRect);

        _dimTopLayer.hidden = NO;
        _dimTopLayer.frame = NSMakeRect(0, maxY, width, MAX(0, height - maxY));
        _dimBottomLayer.hidden = NO;
        _dimBottomLayer.frame = NSMakeRect(0, 0, width, MAX(0, minY));
        _dimLeftLayer.hidden = NO;
        _dimLeftLayer.frame = NSMakeRect(0, minY, MAX(0, minX), MAX(0, maxY - minY));
        _dimRightLayer.hidden = NO;
        _dimRightLayer.frame = NSMakeRect(maxX, minY, MAX(0, width - maxX), MAX(0, maxY - minY));

        // Rule-of-thirds grid
        BOOL showGrid = (_selectionRect.size.width >= 60.0 && _selectionRect.size.height >= 60.0);
        for (int i = 0; i < 4; i++) {
            _gridLayers[i].hidden = !showGrid;
        }
        if (showGrid) {
            _gridLayers[0].frame = NSMakeRect(minX + _selectionRect.size.width / 3.0, minY, 0.75, _selectionRect.size.height);
            _gridLayers[1].frame = NSMakeRect(minX + _selectionRect.size.width * (2.0 / 3.0), minY, 0.75, _selectionRect.size.height);
            _gridLayers[2].frame = NSMakeRect(minX, minY + _selectionRect.size.height / 3.0, _selectionRect.size.width, 0.75);
            _gridLayers[3].frame = NSMakeRect(minX, minY + _selectionRect.size.height * (2.0 / 3.0), _selectionRect.size.width, 0.75);
        }

        // Outer accent border (2px) & crisp inner white hairline (1px)
        CGFloat bw = 2.0;
        _borderLayers[0].frame = NSMakeRect(minX, maxY - bw, _selectionRect.size.width, bw); // top
        _borderLayers[1].frame = NSMakeRect(minX, minY, _selectionRect.size.width, bw);      // bottom
        _borderLayers[2].frame = NSMakeRect(minX, minY, bw, _selectionRect.size.height);     // left
        _borderLayers[3].frame = NSMakeRect(maxX - bw, minY, bw, _selectionRect.size.height);// right

        _innerBorderLayers[0].frame = NSMakeRect(minX + 1.0, maxY - 2.0, MAX(0, _selectionRect.size.width - 2.0), 1.0);
        _innerBorderLayers[1].frame = NSMakeRect(minX + 1.0, minY + 1.0, MAX(0, _selectionRect.size.width - 2.0), 1.0);
        _innerBorderLayers[2].frame = NSMakeRect(minX + 1.0, minY + 1.0, 1.0, MAX(0, _selectionRect.size.height - 2.0));
        _innerBorderLayers[3].frame = NSMakeRect(maxX - 2.0, minY + 1.0, 1.0, MAX(0, _selectionRect.size.height - 2.0));

        NSPoint corners[4] = {
            NSMakePoint(minX, minY),
            NSMakePoint(maxX, minY),
            NSMakePoint(minX, maxY),
            NSMakePoint(maxX, maxY)
        };
        for (int i = 0; i < 4; i++) {
            _borderLayers[i].backgroundColor = accentCG;
            _borderLayers[i].hidden = NO;
            _innerBorderLayers[i].hidden = NO;
            _cornerLayers[i].backgroundColor = modeAccent.CGColor;
            _cornerLayers[i].frame = NSMakeRect(corners[i].x - 5.0, corners[i].y - 5.0, 10.0, 10.0);
            _cornerLayers[i].hidden = NO;
        }

        NSString *prefix = (self.captureMode == CSCaptureModeVideo) ? @"● REC " : @"";
        _dimensionBadgeView.text = [NSString stringWithFormat:@"%@%ld × %ld pt",
                                    prefix,
                                    (long)floor(_selectionRect.size.width),
                                    (long)floor(_selectionRect.size.height)];
        _dimensionBadgeView.accentColor = modeAccent;
        NSSize bSize = [_dimensionBadgeView preferredSize];
        CGFloat bx = MIN(MAX(minX, 4.0), width - bSize.width - 4.0);
        CGFloat by = maxY + 8.0;
        if (by + bSize.height > height) {
            by = minY - bSize.height - 8.0;
        }
        _dimensionBadgeView.frame = NSMakeRect(bx, by, bSize.width, bSize.height);
        _dimensionBadgeView.hidden = NO;
        [_dimensionBadgeView setNeedsDisplay:YES];
    }

    BOOL showCross = _hasMousePoint && !NSPointInRect(_mousePoint, controlBarRect);
    if (showCross) {
        CGColorRef guideCG = [modeAccent colorWithAlphaComponent:0.32].CGColor;
        _crossHLayer.backgroundColor = guideCG;
        _crossVLayer.backgroundColor = guideCG;
        _crossHLayer.frame = NSMakeRect(0, _mousePoint.y, width, 1.0);
        _crossVLayer.frame = NSMakeRect(_mousePoint.x, 0, 1.0, height);
        _crossCenterHLayer.frame = NSMakeRect(_mousePoint.x - 16.0, _mousePoint.y - 0.6, 32.0, 1.2);
        _crossCenterVLayer.frame = NSMakeRect(_mousePoint.x - 0.6, _mousePoint.y - 16.0, 1.2, 32.0);
        _crossHLayer.hidden = NO;
        _crossVLayer.hidden = NO;
        _crossCenterHLayer.hidden = NO;
        _crossCenterVLayer.hidden = NO;

        if (!hasSelection) {
            _coordBadgeView.text = [NSString stringWithFormat:@"%ld, %ld",
                                    (long)lround(_mousePoint.x),
                                    (long)lround(_mousePoint.y)];
            NSSize cs = [_coordBadgeView preferredSize];
            _coordBadgeView.frame = NSMakeRect(_mousePoint.x + 14.0, _mousePoint.y - cs.height - 14.0, cs.width, cs.height);
            _coordBadgeView.hidden = NO;
            [_coordBadgeView setNeedsDisplay:YES];
        } else {
            _coordBadgeView.hidden = YES;
        }
    } else {
        _crossHLayer.hidden = YES;
        _crossVLayer.hidden = YES;
        _crossCenterHLayer.hidden = YES;
        _crossCenterVLayer.hidden = YES;
        _coordBadgeView.hidden = YES;
    }

    [CATransaction commit];
}

- (void)finishWithScreenRect:(NSRect)screenRect {
    SelectionScreenshotCompletionBlock ssBlock = self.screenshotCompletion;
    SelectionModeCompletionBlock modeBlock = self.modeCompletion;
    SelectionCompletionBlock compBlock = self.completion;
    CSCaptureMode mode = self.captureMode;
    BOOL mic = self.recordMicrophone;
    NSDictionary<NSValue *, id> *snapshots = _frozenSnapshots;

    NSImage *croppedFrozen = nil;
    if (mode == CSCaptureModeScreenshot && ssBlock != nil && snapshots.count > 0) {
        croppedFrozen = CropTightNSImageFromFrozenImages(snapshots, screenRect);
    }

    self.screenshotCompletion = nil;
    self.modeCompletion = nil;
    self.completion = nil;
    self.cancelHandler = nil;
    [self releaseFrozenSnapshots];
    [self.window orderOut:nil];
    [self.window close];

    if (mode == CSCaptureModeScreenshot && ssBlock != nil) {
        ssBlock(screenRect, croppedFrozen);
    } else if (modeBlock != nil) {
        modeBlock(screenRect, mode, mic);
    } else if (compBlock != nil) {
        compBlock(screenRect);
    }
}

- (void)triggerFullScreenOnActiveScreen {
    NSScreen *target = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSPoint mouseScreen = [NSEvent mouseLocation];
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect(mouseScreen, screen.frame)) {
            target = screen;
            break;
        }
    }
    if (target != nil) {
        [self finishWithScreenRect:target.frame];
    }
}

- (void)tearDown {
    [self releaseFrozenSnapshots];
    if (_trackingArea != nil) {
        [self removeTrackingArea:_trackingArea];
        _trackingArea = nil;
    }
    _controlBarView.onSelectMode = nil;
    _controlBarView.onToggleMic = nil;
    _controlBarView.onToggleBlur = nil;
    _controlBarView.onFullScreen = nil;
    _controlBarView.onCancel = nil;
    NSArray<CALayer *> *sublayers = [self.layer.sublayers copy];
    for (CALayer *layer in sublayers) {
        [layer removeFromSuperlayer];
    }
}

#pragma mark - Mouse

- (void)mouseDown:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    _startPoint = point;
    _selectionRect = NSMakeRect(_startPoint.x, _startPoint.y, 0, 0);
    _mouseDown = YES;
    [self updateOverlayLayout];
}

- (void)rightMouseDown:(NSEvent *)event {
    if (self.cancelHandler != nil) {
        SelectionCancelBlock cancel = self.cancelHandler;
        self.cancelHandler = nil;
        cancel();
    }
    [self.window orderOut:nil];
    [self.window close];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_mouseDown) {
        return;
    }
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    _selectionRect = NSMakeRect(MIN(_startPoint.x, point.x),
                                MIN(_startPoint.y, point.y),
                                fabs(point.x - _startPoint.x),
                                fabs(point.y - _startPoint.y));
    _mousePoint = point;
    _hasMousePoint = YES;
    [self updateOverlayLayout];
}

- (void)mouseUp:(NSEvent *)event {
    if (!_mouseDown) {
        return;
    }
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    NSRect rect = NSMakeRect(MIN(_startPoint.x, point.x),
                             MIN(_startPoint.y, point.y),
                             fabs(point.x - _startPoint.x),
                             fabs(point.y - _startPoint.y));
    _mouseDown = NO;

    if (rect.size.width >= 8.0 && rect.size.height >= 8.0) {
        NSRect windowRect = [self convertRect:rect toView:nil];
        NSRect screenRect = [self.window convertRectToScreen:windowRect];
        [self finishWithScreenRect:screenRect];
    } else {
        if (self.cancelHandler != nil) {
            SelectionCancelBlock cancel = self.cancelHandler;
            self.cancelHandler = nil;
            cancel();
        }
        [self.window orderOut:nil];
        [self.window close];
    }
}

- (void)mouseMoved:(NSEvent *)event {
    _mousePoint = [self convertPoint:event.locationInWindow fromView:nil];
    _hasMousePoint = YES;
    [self updateOverlayLayout];
}

@end

#pragma mark - SelectionWindow

@implementation SelectionWindow {
    id _globalKeyMonitor;
    id _localKeyMonitor;
}

- (instancetype)initWithCompletion:(SelectionCompletionBlock)completion
                            cancel:(SelectionCancelBlock)cancel {
    return [self initWithInitialMode:CSCaptureModeScreenshot
                    recordMicrophone:NO
                      modeCompletion:^(NSRect screenRect, CSCaptureMode mode, BOOL recordMicrophone) {
                          (void)mode;
                          (void)recordMicrophone;
                          if (completion != nil) {
                              completion(screenRect);
                          }
                      }
                              cancel:cancel];
}

- (instancetype)initWithInitialMode:(CSCaptureMode)initialMode
                   recordMicrophone:(BOOL)recordMicrophone
                     modeCompletion:(SelectionModeCompletionBlock)modeCompletion
                             cancel:(SelectionCancelBlock)cancel {
    NSRect unionFrame = NSZeroRect;
    for (NSScreen *screen in [NSScreen screens]) {
        unionFrame = NSUnionRect(unionFrame, screen.frame);
    }
    if (NSIsEmptyRect(unionFrame)) {
        unionFrame = [NSScreen mainScreen].frame;
    }

    self = [super initWithContentRect:unionFrame
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self == nil) {
        return nil;
    }

    _captureMode = initialMode;
    _recordMicrophone = recordMicrophone;

    NSInteger blur = [[NSUserDefaults standardUserDefaults] objectForKey:@"CSVideoMotionBlur"]
        ? [[NSUserDefaults standardUserDefaults] integerForKey:@"CSVideoMotionBlur"]
        : 0;
    _motionBlurEnabled = (blur != 0);

    self.floatingPanel = YES;
    self.becomesKeyOnlyIfNeeded = NO;
    self.worksWhenModal = YES;
    self.hidesOnDeactivate = NO;
    self.level = NSScreenSaverWindowLevel;
    self.releasedWhenClosed = NO;
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = NO;
    self.collectionBehavior = (NSWindowCollectionBehaviorCanJoinAllSpaces |
                               NSWindowCollectionBehaviorFullScreenAuxiliary |
                               NSWindowCollectionBehaviorStationary |
                               NSWindowCollectionBehaviorIgnoresCycle);
    self.ignoresMouseEvents = NO;
    self.acceptsMouseMovedEvents = YES;
    [self setFrame:unionFrame display:YES];

    SelectionView *view = [[SelectionView alloc] initWithFrame:NSMakeRect(0, 0, unionFrame.size.width, unionFrame.size.height)];
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    view.captureMode = initialMode;
    view.recordMicrophone = recordMicrophone;
    view.motionBlurEnabled = _motionBlurEnabled;
    view.modeCompletion = modeCompletion;
    view.cancelHandler = cancel;
    self.contentView = view;

    __weak typeof(self) weakSelf = self;
    _globalKeyMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskKeyDown
                                                               handler:^(NSEvent *event) {
        if (event.keyCode == 53) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf cancelOperation:nil];
            });
        }
    }];
    _localKeyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
                                                             handler:^NSEvent *(NSEvent *event) {
        if ([weakSelf handleSelectionKeyEvent:event]) {
            return nil;
        }
        return event;
    }];

    return self;
}

- (void)setScreenshotCompletion:(SelectionScreenshotCompletionBlock)screenshotCompletion {
    _screenshotCompletion = [screenshotCompletion copy];
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        ((SelectionView *)self.contentView).screenshotCompletion = _screenshotCompletion;
    }
}

- (void)setFrozenScreenSnapshots:(nullable NSDictionary<NSValue *, id> *)snapshots {
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        [(SelectionView *)self.contentView setFrozenScreenSnapshots:snapshots];
    }
}

- (void)releaseFrozenSnapshots {
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        [(SelectionView *)self.contentView releaseFrozenSnapshots];
    }
}

- (void)setCaptureMode:(CSCaptureMode)captureMode {
    CSCaptureMode oldMode = _captureMode;
    _captureMode = captureMode;
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        SelectionView *view = (SelectionView *)self.contentView;
        view.captureMode = captureMode;
        if (oldMode != captureMode) {
            if (captureMode == CSCaptureModeVideo) {
                [self releaseFrozenSnapshots];
                malloc_zone_pressure_relief(NULL, 0);
            } else if (captureMode == CSCaptureModeScreenshot && getenv("CS_TEST_MODE") == NULL && self.isVisible) {
                [self orderOut:nil];
                NSMutableDictionary<NSValue *, id> *snaps = [NSMutableDictionary dictionary];
                for (NSScreen *screen in [NSScreen screens]) {
                    CGImageRef img = CaptureDisplayFrozenExcludingSelf(screen);
                    if (img != NULL) {
                        snaps[[NSValue valueWithRect:screen.frame]] = CFBridgingRelease(img);
                    }
                }
                [self setFrozenScreenSnapshots:snaps];
                [self orderFrontRegardless];
                [self makeKeyAndOrderFront:nil];
            }
        }
    }
}

- (void)setRecordMicrophone:(BOOL)recordMicrophone {
    _recordMicrophone = recordMicrophone;
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        SelectionView *view = (SelectionView *)self.contentView;
        view.recordMicrophone = recordMicrophone;
    }
}

- (void)setMotionBlurEnabled:(BOOL)motionBlurEnabled {
    _motionBlurEnabled = motionBlurEnabled;
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        SelectionView *view = (SelectionView *)self.contentView;
        view.motionBlurEnabled = motionBlurEnabled;
    }
}

- (BOOL)handleSelectionKeyEvent:(NSEvent *)event {
    if (event.keyCode == 53) { // Escape
        [self cancelOperation:nil];
        return YES;
    }
    if (event.keyCode == 48) { // Tab toggles Screenshot <-> Video
        self.captureMode = (self.captureMode == CSCaptureModeScreenshot)
            ? CSCaptureModeVideo
            : CSCaptureModeScreenshot;
        return YES;
    }
    NSString *chars = event.charactersIgnoringModifiers.lowercaseString;
    if ([chars isEqualToString:@"v"] || [chars isEqualToString:@"2"]) {
        self.captureMode = CSCaptureModeVideo;
        return YES;
    }
    if ([chars isEqualToString:@"s"] || [chars isEqualToString:@"1"]) {
        self.captureMode = CSCaptureModeScreenshot;
        return YES;
    }
    if ([chars isEqualToString:@"m"]) {
        self.recordMicrophone = !self.recordMicrophone;
        self.captureMode = CSCaptureModeVideo;
        return YES;
    }
    if ([chars isEqualToString:@"b"]) {
        self.motionBlurEnabled = !self.motionBlurEnabled;
        [[NSUserDefaults standardUserDefaults] setInteger:(self.motionBlurEnabled ? 1 : 0) forKey:@"CSVideoMotionBlur"];
        return YES;
    }
    if ([chars isEqualToString:@"f"] || event.keyCode == 36) { // F or Return -> Full Screen
        if ([self.contentView isKindOfClass:[SelectionView class]]) {
            [(SelectionView *)self.contentView triggerFullScreenOnActiveScreen];
            return YES;
        }
    }
    return NO;
}

- (void)removeKeyMonitors {
    if (_globalKeyMonitor != nil) {
        [NSEvent removeMonitor:_globalKeyMonitor];
        _globalKeyMonitor = nil;
    }
    if (_localKeyMonitor != nil) {
        [NSEvent removeMonitor:_localKeyMonitor];
        _localKeyMonitor = nil;
    }
}

- (void)close {
    [[CSHoverTooltipManager sharedManager] cancelHover];
    [self removeKeyMonitors];
    if ([self.contentView isKindOfClass:[SelectionView class]]) {
        SelectionView *view = (SelectionView *)self.contentView;
        SelectionCancelBlock cancel = view.cancelHandler;
        view.screenshotCompletion = nil;
        view.modeCompletion = nil;
        view.completion = nil;
        view.cancelHandler = nil;
        [view tearDown];
        if (cancel != nil) {
            cancel();
        }
    }
    [self orderOut:nil];
    self.contentView = [[NSView alloc] initWithFrame:NSZeroRect];
    [super close];
    malloc_zone_pressure_relief(NULL, 0);
}

- (void)dealloc {
    [self removeKeyMonitors];
}

- (NSRect)constrainFrameRect:(NSRect)frameRect toScreen:(nullable NSScreen *)screen {
    return frameRect;
}

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return YES;
}

- (void)keyDown:(NSEvent *)event {
    if ([self handleSelectionKeyEvent:event]) {
        return;
    }
    [super keyDown:event];
}

- (void)cancelOperation:(id)sender {
    SelectionView *view = (SelectionView *)self.contentView;
    if ([view isKindOfClass:[SelectionView class]] && view.cancelHandler != nil) {
        SelectionCancelBlock cancel = view.cancelHandler;
        view.cancelHandler = nil;
        cancel();
    }
    [self close];
}

@end
