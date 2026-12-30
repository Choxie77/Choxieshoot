#import "CaptureOverlay.h"
#import <malloc/malloc.h>
#import "CSControls.h"
#import "CSHoverTooltip.h"
#import "CSMediaDevices.h"
#import "CSNotice.h"
#import "CSTheme.h"
#import "CSVideoSettingsPanel.h"
#import "ChoxieshootPreferences.h"
#import "FaceCamBubbleWindow.h"
#import "ScreenshotCapture.h"
#import <Carbon/Carbon.h>
#import <malloc/malloc.h>

typedef NSDictionary<NSValue *, id> CSSnapshots;  // screen frame -> CGImage

static CSSnapshots *FreezeScreens(void) {
    NSMutableDictionary<NSValue *, id> *snapshots = [NSMutableDictionary dictionary];
    if (getenv("CS_TEST_MODE") != NULL) {
        return snapshots;
    }
    for (NSScreen *screen in [NSScreen screens]) {
        CGImageRef image = CaptureDisplayFrozenExcludingSelf(screen);
        if (image != NULL) {
            snapshots[[NSValue valueWithRect:screen.frame]] = CFBridgingRelease(image);
        }
    }
    return snapshots;
}

NSImage * _Nullable CSCaptureArea(NSRect screenRect) {
    return CropTightNSImageFromFrozenImages(FreezeScreens(), screenRect);
}

@implementation CSCaptureResult
@end

@class CSOverlayView;

@interface CaptureOverlay ()
@property (nonatomic, strong) CSSnapshots *snapshots;
@property (nonatomic, copy) NSArray<NSValue *> *windowFrames;  // front to back, AppKit coordinates
@property (nonatomic) BOOL dragging;
@property (nonatomic, strong, readwrite, nullable) CSVideoSettingsPanel *videoSettingsPanel;
@property (nonatomic, strong, readwrite, nullable) FaceCamBubbleWindow *faceCamWindow;
- (void)refreshViews;
- (void)finishFullScreen;
- (void)requestFullFrameFaceCam;
- (void)hideVideoSettings;
- (BOOL)isVideoSettingsVisible;
- (void)syncFaceCamPreview;
@end

@interface CSOverlayPanel : NSPanel
@property (nonatomic, weak, nullable) CaptureOverlay *ownerOverlay;
@end

@implementation CSOverlayPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (NSRect)constrainFrameRect:(NSRect)rect toScreen:(NSScreen *)screen { return rect; }
- (void)keyDown:(NSEvent *)event {
    // Fallback if local key monitor did not catch the event first.
    if (self.ownerOverlay != nil) {
        return;
    }
    [super keyDown:event];
}
@end

#pragma mark - Bar

@interface CSOverlayBar : NSView
@property (nonatomic, weak) CaptureOverlay *overlay;
- (void)refresh;
@end

@implementation CSOverlayBar {
    CSSegments *_modes;
    NSView *_divider;
    CSButton *_cam, *_faceCamFull, *_mic, *_sound, *_devices, *_full, *_close;
}

- (instancetype)initWithOverlay:(CaptureOverlay *)overlay {
    if ((self = [super initWithFrame:NSMakeRect(0, 0, 100, 48)])) {
        _overlay = overlay;
        self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        self.wantsLayer = YES;
        [CSTheme drawForView:self block:^{
            self.layer.backgroundColor = [CSTheme hudSurface].CGColor;
            self.layer.borderColor = [CSTheme hudBorder].CGColor;
        }];
        self.layer.cornerRadius = CSRadiusLarge;
        self.layer.borderWidth = 1.0;

        _modes = [[CSSegments alloc] initWithFrame:NSZeroRect];
        _modes.labels = @[@"Screenshot", @"Video", @"Text"];
        __weak typeof(self) weakSelf = self;
        _modes.onSelect = ^(NSInteger index) { weakSelf.overlay.mode = (CSCaptureMode)index; };
        [self addSubview:_modes];

        _divider = [[NSView alloc] initWithFrame:NSMakeRect(0, 14.0, 1.0, 20.0)];
        _divider.wantsLayer = YES;
        [CSTheme drawForView:self block:^{
            self->_divider.layer.backgroundColor = [CSTheme hudBorder].CGColor;
        }];
        [self addSubview:_divider];

        _cam = [self button:nil symbol:@"video.slash" action:@selector(toggleCam:) title:@"Face cam" shortcut:@"C"
                explanation:@"Shows a circular camera bubble over your recording."];
        _faceCamFull = [self button:nil symbol:@"web.camera" action:@selector(startFullFrameFaceCam:) title:@"Full-frame face cam" shortcut:@"B"
                        explanation:@"Records your camera full-frame in the background so you can keep working."];
        _mic = [self button:nil symbol:@"mic.fill" action:@selector(toggleMic:) title:@"Microphone" shortcut:@"M"
                explanation:@"Records your voice along with the screen."];
        _sound = [self button:nil symbol:@"speaker.wave.2.fill" action:@selector(toggleSound:) title:@"Mac sound" shortcut:@"A"
                  explanation:@"Records what is playing on this Mac. Needs macOS 13 or later."];
        _devices = [self button:@"Devices" symbol:@"slider.horizontal.3" action:@selector(openDevices:) title:@"Video & devices" shortcut:@","
                    explanation:@"Pick your camera, microphone, audio output, and face cam style."];
        _full = [self button:@"Full screen" symbol:nil action:@selector(fullScreen:) title:@"Full screen" shortcut:@"↩"
                 explanation:@"Takes the whole screen the pointer is on."];
        _close = [self button:nil symbol:@"xmark" action:@selector(close:) title:@"Cancel" shortcut:@"Esc"
                  explanation:@"Closes this without capturing anything."];
        _close.kind = CSButtonKindGhost;
        [self refresh];
    }
    return self;
}

- (CSButton *)button:(nullable NSString *)text symbol:(nullable NSString *)symbol action:(SEL)action
               title:(NSString *)title shortcut:(NSString *)shortcut explanation:(NSString *)explanation {
    CSButton *button = [CSButton buttonWithTitle:text symbol:symbol kind:CSButtonKindPlain target:self action:action];
    [CSTheme drawForView:self block:^{
        button.accentColor = [CSTheme videoAccent];
    }];
    [button setAccessibilityLabel:title];
    [[CSHoverTooltipManager sharedManager] registerView:button title:title shortcut:shortcut explanation:explanation];
    [self addSubview:button];
    return button;
}

- (void)refresh {
    BOOL video = self.overlay.mode == CSCaptureModeVideo;
    _modes.selectedIndex = self.overlay.mode;
    [CSTheme drawForView:self block:^{
        self->_modes.accentColor = video ? [CSTheme videoAccent] : [CSTheme accent];
        self.layer.backgroundColor = [CSTheme hudSurface].CGColor;
        self.layer.borderColor = [CSTheme hudBorder].CGColor;
        self->_divider.layer.backgroundColor = [CSTheme hudBorder].CGColor;
        for (CSButton *btn in @[self->_cam, self->_faceCamFull, self->_mic, self->_sound, self->_devices, self->_full, self->_close]) {
            btn.accentColor = video ? [CSTheme videoAccent] : [CSTheme accent];
        }
    }];
    BOOL canRecordSound = NO;
    if (@available(macOS 13.0, *)) { canRecordSound = YES; }
    _cam.hidden = !video;
    _faceCamFull.hidden = !video;
    _mic.hidden = !video;
    _sound.hidden = !video || !canRecordSound;
    _devices.hidden = !video;
    _cam.active = [CSPrefs boolForKey:CSRecordCameraKey];
    _cam.symbolName = _cam.active ? @"video.fill" : @"video.slash";
    _faceCamFull.active = NO;
    _mic.active = [CSPrefs boolForKey:CSRecordMicrophoneKey];
    _mic.symbolName = _mic.active ? @"mic.fill" : @"mic.slash";
    _sound.active = [CSPrefs boolForKey:CSRecordSystemAudioKey];
    _sound.symbolName = _sound.active ? @"speaker.wave.2.fill" : @"speaker.slash";
    _devices.active = [self.overlay isVideoSettingsVisible];

    CGFloat x = 8.0;
    _modes.frame = NSMakeRect(x, 8.0, [_modes fittingWidth], 32.0);
    x = NSMaxX(_modes.frame) + 10.0;
    _divider.frame = NSMakeRect(x, 14.0, 1.0, 20.0);
    x += 11.0;
    for (CSButton *button in @[_cam, _faceCamFull, _mic, _sound, _devices, _full, _close]) {
        if (button.hidden) {
            continue;
        }
        CGFloat width = button.title.length > 0 ? [button fittingWidth] : 34.0;
        button.frame = NSMakeRect(x, 8.0, width, 32.0);
        x += width + 6.0;
    }
    x += 2.0;
    [self setFrameSize:NSMakeSize(x, 48.0)];
}

- (void)toggleCam:(id)sender {
    [CSPrefs setBool:![CSPrefs boolForKey:CSRecordCameraKey] forKey:CSRecordCameraKey];
    [self.overlay syncFaceCamPreview];
    [self.overlay refreshViews];
    if ([self.overlay isVideoSettingsVisible]) {
        [self.overlay.videoSettingsPanel reloadDevicesAndState];
    }
}
- (void)toggleMic:(id)sender {
    [CSPrefs setBool:!_mic.active forKey:CSRecordMicrophoneKey];
    [self.overlay refreshViews];
    if ([self.overlay isVideoSettingsVisible]) {
        [self.overlay.videoSettingsPanel reloadDevicesAndState];
    }
}
- (void)toggleSound:(id)sender {
    [CSPrefs setBool:!_sound.active forKey:CSRecordSystemAudioKey];
    [self.overlay refreshViews];
    if ([self.overlay isVideoSettingsVisible]) {
        [self.overlay.videoSettingsPanel reloadDevicesAndState];
    }
}
- (void)startFullFrameFaceCam:(id)sender { [self.overlay requestFullFrameFaceCam]; }
- (void)openDevices:(id)sender { [self.overlay toggleVideoSettings]; }
- (void)fullScreen:(id)sender { [self.overlay finishFullScreen]; }
- (void)close:(id)sender { [self.overlay cancel]; }

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)mouseDown:(NSEvent *)event {}  // Between the buttons: do not start a selection underneath.
- (void)cursorUpdate:(NSEvent *)event { [[NSCursor arrowCursor] set]; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:[NSCursor arrowCursor]]; }

@end

#pragma mark - Label

@interface CSOverlayLabel : NSView
@property (nonatomic, copy) NSString *text;
@end

@implementation CSOverlayLabel
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (NSDictionary *)attributes {
    return @{NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium],
             NSForegroundColorAttributeName: [NSColor whiteColor]};
}
- (void)setText:(NSString *)text {
    if (![_text isEqualToString:text]) {
        _text = [text copy];
        NSSize size = [text sizeWithAttributes:[self attributes]];
        [self setFrameSize:NSMakeSize(ceil(size.width) + 18.0, 24.0)];
        self.needsDisplay = YES;
    }
}
- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5) xRadius:CSRadiusSmall yRadius:CSRadiusSmall];
    [[CSTheme hudSurface] setFill];
    [pill fill];
    [[CSTheme hudBorder] setStroke];
    pill.lineWidth = 1.0;
    [pill stroke];
    [self.text drawAtPoint:NSMakePoint(9.0, 4.5) withAttributes:[self attributes]];
}
@end

#pragma mark - One screen

/// Built from a handful of solid layers rather than one screen-sized bitmap, which keeps memory flat.
@interface CSOverlayView : NSView
@property (nonatomic, weak) CaptureOverlay *overlay;
- (void)markBarNeedsRefresh;
- (void)refresh;
- (void)resetDragState;
- (void)updateHoveredWindow;
- (void)setBackdrop:(nullable id)image;
- (NSRect)barScreenFrame;
@end

@implementation CSOverlayView {
    CALayer *_backdrop;
    CALayer *_dim[4];
    CALayer *_outline;
    CALayer *_textTintLayer;
    CAShapeLayer *_textCornersLayer;
    CSOverlayBar *_bar;
    CSOverlayLabel *_hint;
    CSOverlayLabel *_size;

    BOOL _pressed, _dragged;
    BOOL _barNeedsRefresh;
    NSPoint _anchor, _last;
    NSRect _selection;
    NSRect _hoveredWindow;
}

- (instancetype)initWithFrame:(NSRect)frame overlay:(CaptureOverlay *)overlay {
    if ((self = [super initWithFrame:frame])) {
        _overlay = overlay;
        _barNeedsRefresh = YES;
        self.wantsLayer = YES;
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawNever;
        _backdrop = [CALayer layer];
        _backdrop.frame = self.bounds;
        _backdrop.contentsGravity = kCAGravityResize;
        _backdrop.backgroundColor = nil;
        [self.layer addSublayer:_backdrop];
        CGColorRef dim = [NSColor colorWithWhite:0.0 alpha:[CSTheme selectionDimAlpha]].CGColor;
        for (int i = 0; i < 4; i++) {
            _dim[i] = [CALayer layer];
            _dim[i].backgroundColor = dim;
            [self.layer addSublayer:_dim[i]];
        }
        _textTintLayer = [CALayer layer];
        _textTintLayer.backgroundColor = [NSColor colorWithSRGBRed:0.125 green:0.796 blue:0.702 alpha:0.09].CGColor;
        _textTintLayer.hidden = YES;
        [self.layer addSublayer:_textTintLayer];

        _outline = [CALayer layer];
        _outline.borderWidth = 2.0;
        [self.layer addSublayer:_outline];

        _textCornersLayer = [CAShapeLayer layer];
        _textCornersLayer.fillColor = nil;
        _textCornersLayer.lineWidth = 3.0;
        _textCornersLayer.lineCap = kCALineCapRound;
        _textCornersLayer.lineJoin = kCALineJoinRound;
        _textCornersLayer.hidden = YES;
        [self.layer addSublayer:_textCornersLayer];

        _hint = [[CSOverlayLabel alloc] initWithFrame:NSZeroRect];
        _size = [[CSOverlayLabel alloc] initWithFrame:NSZeroRect];
        _bar = [[CSOverlayBar alloc] initWithOverlay:overlay];
        [self addSubview:_hint];
        [self addSubview:_size];
        [self addSubview:_bar];
        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                                                    NSTrackingCursorUpdate | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self userInfo:nil]];
    }
    return self;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)cursorUpdate:(NSEvent *)event { [[NSCursor crosshairCursor] set]; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:[NSCursor crosshairCursor]]; }

- (void)setBackdrop:(nullable id)image {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _backdrop.contents = image;
    _backdrop.backgroundColor = nil;
    [CATransaction commit];
}

- (void)resetDragState {
    _pressed = NO;
    _dragged = NO;
    _selection = NSZeroRect;
    _hoveredWindow = NSZeroRect;
    self.overlay.dragging = NO;
}

- (NSRect)barScreenFrame {
    return [self screenRectFor:_bar.frame];
}

- (void)markBarNeedsRefresh { _barNeedsRefresh = YES; }

- (NSRect)screenRectFor:(NSRect)rect { return [self.window convertRectToScreen:[self convertRect:rect toView:nil]]; }

- (void)updateHoveredWindow {
    _hoveredWindow = NSZeroRect;
    NSPoint mouse = [NSEvent mouseLocation];
    NSPoint local = [self convertPoint:[self.window convertPointFromScreen:mouse] fromView:nil];
    if (!NSPointInRect(mouse, self.window.frame) || NSPointInRect(local, _bar.frame)) {
        return;
    }
    if (self.overlay.isVideoSettingsVisible && NSPointInRect(mouse, self.overlay.videoSettingsPanel.frame)) {
        return;
    }
    if (self.overlay.faceCamWindow.isVisible && NSPointInRect(mouse, self.overlay.faceCamWindow.frame)) {
        return;
    }
    for (NSValue *value in self.overlay.windowFrames) {
        if (NSPointInRect(mouse, value.rectValue)) {
            NSRect visible = NSIntersectionRect(value.rectValue, self.window.frame);
            _hoveredWindow = [self convertRect:[self.window convertRectFromScreen:visible] fromView:nil];
            return;
        }
    }
}

- (void)refresh {
    CaptureOverlay *overlay = self.overlay;
    BOOL isMouseHere = NSPointInRect([NSEvent mouseLocation], self.window.frame);
    NSRect box = _dragged ? _selection : _hoveredWindow;
    BOOL hasBox = NSWidth(box) >= 1.0 && NSHeight(box) >= 1.0;
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _dim[0].frame = hasBox ? CGRectMake(0, NSMaxY(box), w, h - NSMaxY(box)) : self.bounds;
    _dim[1].frame = hasBox ? CGRectMake(0, 0, w, NSMinY(box)) : CGRectZero;
    _dim[2].frame = hasBox ? CGRectMake(0, NSMinY(box), NSMinX(box), NSHeight(box)) : CGRectZero;
    _dim[3].frame = hasBox ? CGRectMake(NSMaxX(box), NSMinY(box), w - NSMaxX(box), NSHeight(box)) : CGRectZero;
    BOOL isText = (overlay.mode == CSCaptureModeText);
    _outline.hidden = !hasBox;
    _outline.frame = NSInsetRect(box, -2.0, -2.0);
    _outline.borderWidth = isText ? 1.25 : 2.0;
    _textTintLayer.hidden = !(hasBox && isText);
    _textTintLayer.frame = box;
    _textCornersLayer.hidden = !(hasBox && isText);
    [CSTheme drawForView:_bar block:^{
        NSColor *accent = (overlay.mode == CSCaptureModeVideo ? [CSTheme videoAccent] : [CSTheme accent]);
        self->_outline.borderColor = (isText ? [accent colorWithAlphaComponent:0.55] : accent).CGColor;
        self->_textCornersLayer.strokeColor = accent.CGColor;
    }];
    if (hasBox && isText) {
        NSRect r = NSInsetRect(box, -2.5, -2.5);
        CGFloat arm = MIN(16.0, MIN(NSWidth(r), NSHeight(r)) * 0.35);
        CGMutablePathRef path = CGPathCreateMutable();
        // Bottom-left
        CGPathMoveToPoint(path, NULL, NSMinX(r), NSMinY(r) + arm);
        CGPathAddLineToPoint(path, NULL, NSMinX(r), NSMinY(r));
        CGPathAddLineToPoint(path, NULL, NSMinX(r) + arm, NSMinY(r));
        // Bottom-right
        CGPathMoveToPoint(path, NULL, NSMaxX(r) - arm, NSMinY(r));
        CGPathAddLineToPoint(path, NULL, NSMaxX(r), NSMinY(r));
        CGPathAddLineToPoint(path, NULL, NSMaxX(r), NSMinY(r) + arm);
        // Top-left
        CGPathMoveToPoint(path, NULL, NSMinX(r), NSMaxY(r) - arm);
        CGPathAddLineToPoint(path, NULL, NSMinX(r), NSMaxY(r));
        CGPathAddLineToPoint(path, NULL, NSMinX(r) + arm, NSMaxY(r));
        // Top-right
        CGPathMoveToPoint(path, NULL, NSMaxX(r) - arm, NSMaxY(r));
        CGPathAddLineToPoint(path, NULL, NSMaxX(r), NSMaxY(r));
        CGPathAddLineToPoint(path, NULL, NSMaxX(r), NSMaxY(r) - arm);
        _textCornersLayer.path = path;
        CGPathRelease(path);
    }
    [CATransaction commit];

    BOOL hideBar = !isMouseHere || _dragged;
    _bar.hidden = hideBar;
    _hint.hidden = hideBar;
    if (!hideBar) {
        if (_barNeedsRefresh) {
            [_bar refresh];
            _barNeedsRefresh = NO;
        }
        CGFloat top = NSMaxY(self.window.screen.visibleFrame) - NSMinY(self.window.frame);
        if (!(top > 100.0 && top <= h)) {
            top = h - 30.0;
        }
        [_bar setFrameOrigin:NSMakePoint(floor((w - NSWidth(_bar.frame)) / 2.0), floor(top - 68.0))];
        _hint.text = overlay.mode == CSCaptureModeVideo ? @"Drag the area to record, or click a window"
            : (overlay.mode == CSCaptureModeText ? @"Drag over text, or click a window to copy" : @"Drag an area, or click a window");
        [_hint setFrameOrigin:NSMakePoint(floor((w - NSWidth(_hint.frame)) / 2.0), NSMinY(_bar.frame) - 34.0)];
    }

    _size.hidden = !hasBox;
    if (hasBox) {
        CGFloat scale = self.window.backingScaleFactor;
        _size.text = isText
            ? [NSString stringWithFormat:@"TEXT SCAN · %.0f × %.0f", round(NSWidth(box) * scale), round(NSHeight(box) * scale)]
            : [NSString stringWithFormat:@"%.0f × %.0f", round(NSWidth(box) * scale), round(NSHeight(box) * scale)];
        CGFloat y = NSMaxY(box) + 8.0;
        if (y + 24.0 > h) {
            y = NSMinY(box) - 32.0 >= 0.0 ? NSMinY(box) - 32.0 : NSMaxY(box) - 32.0;
        }
        [_size setFrameOrigin:NSMakePoint(MIN(MAX(NSMinX(box), 6.0), w - NSWidth(_size.frame) - 6.0), y)];
    }
}

- (void)mouseMoved:(NSEvent *)event {
    if (!_pressed) {
        NSRect previous = _hoveredWindow;
        [self updateHoveredWindow];
        if (!NSEqualRects(previous, _hoveredWindow) || _bar.hidden) {
            [self refresh];
        }
    }
}
- (void)mouseEntered:(NSEvent *)event {
    if (self.overlay.dragging) {
        return;
    }
    [self.window makeKeyWindow];
    [self.overlay refreshViews];
}
- (void)mouseExited:(NSEvent *)event {
    if (!_pressed) {
        _hoveredWindow = NSZeroRect;
        [self refresh];
    }
}

- (NSPoint)clampedPoint:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    return NSMakePoint(MIN(MAX(p.x, 0.0), NSWidth(self.bounds)), MIN(MAX(p.y, 0.0), NSHeight(self.bounds)));
}

- (void)mouseDown:(NSEvent *)event {
    [self.overlay hideVideoSettings];
    [self.window makeKeyWindow];
    _pressed = YES;
    _dragged = NO;
    self.overlay.dragging = YES;
    _anchor = _last = [self clampedPoint:event];
    _selection = NSZeroRect;
    [self refresh];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_pressed) {
        return;
    }
    NSPoint p = [self clampedPoint:event];
    if (!_dragged && hypot(p.x - _anchor.x, p.y - _anchor.y) < 4.0) {
        return;
    }
    _dragged = YES;
    if (CGEventSourceKeyState(kCGEventSourceStateCombinedSessionState, kVK_Space)) {
        // Holding Space moves the whole selection.
        _anchor.x += p.x - _last.x;
        _anchor.y += p.y - _last.y;
    }
    _last = p;
    CGFloat dx = p.x - _anchor.x, dy = p.y - _anchor.y;
    if (event.modifierFlags & NSEventModifierFlagShift) {
        CGFloat side = MIN(fabs(dx), fabs(dy));
        dx = copysign(side, dx);
        dy = copysign(side, dy);
    }
    NSRect rect = NSMakeRect(MIN(_anchor.x, _anchor.x + dx), MIN(_anchor.y, _anchor.y + dy), fabs(dx), fabs(dy));
    // Whole pixels, so the edges of the picture are never blurred.
    _selection = NSIntersectionRect([self backingAlignedRect:rect options:NSAlignAllEdgesNearest], self.bounds);
    [self refresh];
}

- (void)mouseUp:(NSEvent *)event {
    if (!_pressed) {
        return;
    }
    _pressed = NO;
    self.overlay.dragging = NO;
    NSRect rect = _dragged ? _selection : _hoveredWindow;
    if (NSWidth(rect) >= 4.0 && NSHeight(rect) >= 4.0) {
        [self.overlay finishWithScreenRect:[self screenRectFor:rect]];
    } else {
        // A slip of the mouse: stay open and let them try again.
        _dragged = NO;
        [self refresh];
    }
}

- (void)rightMouseDown:(NSEvent *)event { [self.overlay cancel]; }

@end

#pragma mark - Overlay

@implementation CaptureOverlay {
    void (^_completion)(CSCaptureResult * _Nullable);
    NSMutableArray<CSOverlayPanel *> *_panels;
    id _keyMonitor;
}

- (instancetype)initWithMode:(CSCaptureMode)mode completion:(void (^)(CSCaptureResult * _Nullable))completion {
    if ((self = [super init])) {
        _mode = mode;
        _completion = [completion copy];
        _panels = [NSMutableArray array];
        _snapshots = mode == CSCaptureModeVideo ? @{} : FreezeScreens();
        _windowFrames = [self findWindowFrames];
    }
    return self;
}

- (NSArray<NSWindow *> *)windows { return [_panels copy]; }

/// Ordinary windows of other apps, so a click can pick one.
- (NSArray<NSValue *> *)findWindowFrames {
    NSArray<NSDictionary *> *list = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    CGFloat primaryHeight = NSHeight([NSScreen screens].firstObject.frame);
    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    for (NSDictionary *info in list) {
        CGRect bounds = CGRectZero;
        CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)info[(id)kCGWindowBounds], &bounds);
        if ([info[(id)kCGWindowLayer] integerValue] != 0 || [info[(id)kCGWindowOwnerPID] intValue] == getpid() ||
            [info[(id)kCGWindowAlpha] doubleValue] < 0.1 || bounds.size.width < 60.0 || bounds.size.height < 40.0) {
            continue;
        }
        [frames addObject:[NSValue valueWithRect:NSMakeRect(bounds.origin.x, primaryHeight - CGRectGetMaxY(bounds),
                                                            bounds.size.width, bounds.size.height)]];
    }
    return frames;
}

- (void)show {
    // One window per screen: macOS will not draw a single window across displays that have separate Spaces.
    for (NSScreen *screen in [NSScreen screens]) {
        CSOverlayPanel *panel = [[CSOverlayPanel alloc] initWithContentRect:screen.frame
                                                                  styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                                    backing:NSBackingStoreBuffered defer:NO];
        panel.ownerOverlay = self;
        panel.level = NSPopUpMenuWindowLevel - 3;
        panel.hidesOnDeactivate = NO;
        panel.releasedWhenClosed = NO;
        panel.opaque = NO;
        panel.backgroundColor = [NSColor colorWithWhite:0.0 alpha:0.06];
        panel.ignoresMouseEvents = NO;
        panel.becomesKeyOnlyIfNeeded = NO;
        panel.hasShadow = NO;
        panel.animationBehavior = NSWindowAnimationBehaviorNone;
        panel.acceptsMouseMovedEvents = YES;
        panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                                   NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
        [panel setFrame:screen.frame display:NO];
        CSOverlayView *view = [[CSOverlayView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(screen.frame), NSHeight(screen.frame)) overlay:self];
        panel.contentView = view;
        [_panels addObject:panel];
    }
    [self refreshViews];
    for (CSOverlayPanel *panel in _panels) {
        [(CSOverlayView *)panel.contentView updateHoveredWindow];
        [(CSOverlayView *)panel.contentView refresh];
        [panel orderFrontRegardless];
    }
    CSOverlayPanel *front = _panels.firstObject;
    for (CSOverlayPanel *panel in _panels) {
        if (NSPointInRect([NSEvent mouseLocation], panel.frame)) {
            front = panel;
        }
    }
    if (getenv("CS_TEST_MODE") == NULL) {
        [NSApp activateIgnoringOtherApps:YES];
    }
    [front makeKeyAndOrderFront:nil];
    [self syncFaceCamPreview];
    __weak typeof(self) weakSelf = self;
    _keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        return [weakSelf handleKey:event] ? nil : event;
    }];
}

- (BOOL)isVideoSettingsVisible {
    return _videoSettingsPanel != nil && _videoSettingsPanel.isVisible;
}

- (void)hideVideoSettings {
    if (_videoSettingsPanel != nil && _videoSettingsPanel.isVisible) {
        [_videoSettingsPanel hidePanel];
        [self refreshViews];
    }
}

- (void)toggleVideoSettings {
    if (self.mode != CSCaptureModeVideo) {
        return;
    }
    if ([self isVideoSettingsVisible]) {
        [self hideVideoSettings];
        return;
    }
    if (_videoSettingsPanel == nil) {
        _videoSettingsPanel = [[CSVideoSettingsPanel alloc] init];
        __weak typeof(self) weakSelf = self;
        _videoSettingsPanel.onChanged = ^{
            [weakSelf syncFaceCamPreview];
            [weakSelf.faceCamWindow reloadFromPreferences];
            [weakSelf refreshViews];
        };
        _videoSettingsPanel.onOpenCreatorSettings = ^{
            dispatch_block_t action = weakSelf.onRequestCreatorSettings;
            [weakSelf cancel];
            if (action != nil) {
                dispatch_async(dispatch_get_main_queue(), action);
            }
        };
        _videoSettingsPanel.onClose = ^{
            [weakSelf refreshViews];
        };
    }
    CSOverlayPanel *targetPanel = _panels.firstObject;
    for (CSOverlayPanel *panel in _panels) {
        if (NSPointInRect([NSEvent mouseLocation], panel.frame)) {
            targetPanel = panel;
            break;
        }
    }
    CSOverlayView *view = (CSOverlayView *)targetPanel.contentView;
    NSRect anchor = view != nil ? [view barScreenFrame] : targetPanel.frame;
    if (NSIsEmptyRect(anchor) || NSWidth(anchor) < 40.0) {
        anchor = NSMakeRect(NSMidX(targetPanel.frame) - 180.0, NSMaxY(targetPanel.screen.visibleFrame) - 96.0, 360.0, 44.0);
    }
    [_videoSettingsPanel showBelowScreenRect:anchor onScreen:targetPanel.screen ?: [NSScreen mainScreen]];
    [self refreshViews];
}

- (void)showFaceCamWindowNow {
    if (_faceCamWindow != nil) {
        [_faceCamWindow reloadFromPreferences];
        [_faceCamWindow setOverlayPresentation:YES];
        [_faceCamWindow orderFrontRegardless];
        [_faceCamWindow startCamera];
        return;
    }
    FaceCamBubbleWindow *bubble = [[FaceCamBubbleWindow alloc] init];
    [bubble setOverlayPresentation:YES];
    __weak typeof(self) weakSelf = self;
    bubble.onRequestClose = ^{
        [CSPrefs setBool:NO forKey:CSRecordCameraKey];
        [weakSelf syncFaceCamPreview];
        [weakSelf refreshViews];
        if ([weakSelf isVideoSettingsVisible]) {
            [weakSelf.videoSettingsPanel reloadDevicesAndState];
        }
    };
    bubble.onAppearanceChanged = ^{
        if ([weakSelf isVideoSettingsVisible]) {
            [weakSelf.videoSettingsPanel reloadDevicesAndState];
        }
    };
    _faceCamWindow = bubble;
    [bubble orderFrontRegardless];
    [bubble startCamera];
}

- (void)syncFaceCamPreview {
    if (_completion == nil || self.mode != CSCaptureModeVideo || ![CSPrefs boolForKey:CSRecordCameraKey]) {
        if (_faceCamWindow != nil) {
            [_faceCamWindow dismissAll];
            _faceCamWindow = nil;
        }
        return;
    }
    if (getenv("CS_TEST_MODE") != NULL) {
        [self showFaceCamWindowNow];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [CSMediaDevices requestCameraAccessIfNeeded:^(BOOL granted) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_completion == nil || self.mode != CSCaptureModeVideo || ![CSPrefs boolForKey:CSRecordCameraKey]) {
            return;
        }
        if (granted) {
            [self showFaceCamWindowNow];
        } else {
            [CSPrefs setBool:NO forKey:CSRecordCameraKey];
            if (self->_faceCamWindow != nil) {
                [self->_faceCamWindow dismissAll];
                self->_faceCamWindow = nil;
            }
            [self refreshViews];
            if ([self isVideoSettingsVisible]) {
                [self->_videoSettingsPanel reloadDevicesAndState];
            }
            [CSNotice showMessage:@"Camera access denied. Allow Choxieshoot in System Settings."];
        }
    }];
}

- (void)refreshViews {
    for (CSOverlayPanel *panel in _panels) {
        CSOverlayView *view = (CSOverlayView *)panel.contentView;
        id image = self.mode == CSCaptureModeVideo ? nil : self.snapshots[[NSValue valueWithRect:panel.frame]];
        [view setBackdrop:image];
        [view markBarNeedsRefresh];
        [view refresh];
    }
}

- (void)setMode:(CSCaptureMode)mode {
    _mode = mode;
    for (CSOverlayPanel *panel in _panels) {
        [(CSOverlayView *)panel.contentView resetDragState];
    }
    if (mode != CSCaptureModeVideo) {
        [self hideVideoSettings];
        if (self.snapshots.count == 0) {
            self.snapshots = FreezeScreens();
        }
    }
    [self syncFaceCamPreview];
    [self refreshViews];
}

- (BOOL)handleKey:(NSEvent *)event {
    NSString *key = event.charactersIgnoringModifiers.lowercaseString;
    if (event.keyCode == kVK_Escape) {
        if ([self isVideoSettingsVisible]) {
            [self hideVideoSettings];
        } else {
            [self cancel];
        }
    } else if (event.keyCode == kVK_Tab) {
        self.mode = (CSCaptureMode)((self.mode + 1) % 3);
    } else if (event.keyCode == kVK_Return || event.keyCode == kVK_ANSI_KeypadEnter || [key isEqualToString:@"f"]) {
        [self finishFullScreen];
    } else if ([key isEqualToString:@"s"] || [key isEqualToString:@"1"]) {
        self.mode = CSCaptureModeScreenshot;
    } else if ([key isEqualToString:@"v"] || [key isEqualToString:@"2"]) {
        self.mode = CSCaptureModeVideo;
    } else if ([key isEqualToString:@"t"] || [key isEqualToString:@"3"]) {
        self.mode = CSCaptureModeText;
    } else if ([key isEqualToString:@"r"] && !NSIsEmptyRect(self.lastArea)) {
        [self finishWithScreenRect:self.lastArea];
    } else if ([key isEqualToString:@"c"] && self.mode == CSCaptureModeVideo) {
        [CSPrefs setBool:![CSPrefs boolForKey:CSRecordCameraKey] forKey:CSRecordCameraKey];
        [self syncFaceCamPreview];
        [self refreshViews];
        if ([self isVideoSettingsVisible]) {
            [_videoSettingsPanel reloadDevicesAndState];
        }
    } else if ([key isEqualToString:@"b"] && self.mode == CSCaptureModeVideo) {
        [self requestFullFrameFaceCam];
    } else if ([key isEqualToString:@","] && self.mode == CSCaptureModeVideo) {
        [self toggleVideoSettings];
    } else if (([key isEqualToString:@"m"] || [key isEqualToString:@"a"]) && self.mode == CSCaptureModeVideo) {
        NSString *setting = [key isEqualToString:@"m"] ? CSRecordMicrophoneKey : CSRecordSystemAudioKey;
        [CSPrefs setBool:![CSPrefs boolForKey:setting] forKey:setting];
        [self refreshViews];
        if ([self isVideoSettingsVisible]) {
            [_videoSettingsPanel reloadDevicesAndState];
        }
    }
    return YES;  // Nothing typed here should reach the app underneath.
}

- (void)requestFullFrameFaceCam {
    dispatch_block_t action = self.onRequestFullFrameFaceCam;
    [self cancel];
    if (action != nil) {
        dispatch_async(dispatch_get_main_queue(), action);
    }
}

- (void)finishFullScreen {
    NSScreen *target = [NSScreen mainScreen];
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect([NSEvent mouseLocation], screen.frame)) {
            target = screen;
        }
    }
    [self finishWithScreenRect:target.frame];
}

- (void)finishWithScreenRect:(NSRect)screenRect {
    CSCaptureResult *result = [[CSCaptureResult alloc] init];
    result.mode = self.mode;
    result.screenRect = screenRect;
    if (self.mode != CSCaptureModeVideo) {
        result.image = CropTightNSImageFromFrozenImages(self.snapshots, screenRect);
    } else if (_faceCamWindow != nil) {
        result.faceCamWindow = _faceCamWindow;
        _faceCamWindow = nil;
    }
    [self endWithResult:result];
}

- (void)cancel { [self endWithResult:nil]; }

- (void)endWithResult:(nullable CSCaptureResult *)result {
    void (^completion)(CSCaptureResult *) = _completion;
    if (completion == nil) {
        return;
    }
    _completion = nil;
    [[CSHoverTooltipManager sharedManager] cancelHover];
    if (_keyMonitor != nil) {
        [NSEvent removeMonitor:_keyMonitor];
        _keyMonitor = nil;
    }
    if (_videoSettingsPanel != nil) {
        [_videoSettingsPanel hidePanel];
        [_videoSettingsPanel close];
        _videoSettingsPanel = nil;
    }
    if (_faceCamWindow != nil) {
        [_faceCamWindow dismissAll];
        _faceCamWindow = nil;
    }
    self.snapshots = @{};
    NSArray<CSOverlayPanel *> *panels = _panels;
    _panels = [NSMutableArray array];
    for (CSOverlayPanel *panel in panels) {
        [(CSOverlayView *)panel.contentView setBackdrop:nil];
        [panel orderOut:nil];
    }
    // AppKit may still be delivering the click or key that got us here, so let go of the windows afterwards.
    dispatch_async(dispatch_get_main_queue(), ^{
        for (CSOverlayPanel *panel in panels) {
            [panel close];
        }
        malloc_zone_pressure_relief(NULL, 0);
    });
    completion(result);
}

- (void)dealloc {
    if (_keyMonitor != nil) {
        [NSEvent removeMonitor:_keyMonitor];
    }
    if (_videoSettingsPanel != nil) {
        [_videoSettingsPanel hidePanel];
        [_videoSettingsPanel close];
    }
    if (_faceCamWindow != nil) {
        [_faceCamWindow dismissAll];
    }
}

@end
