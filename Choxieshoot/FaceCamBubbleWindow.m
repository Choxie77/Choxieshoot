#import "FaceCamBubbleWindow.h"
#import "CSControls.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

const CGFloat CSFaceCamSizeSmall = 140.0;
const CGFloat CSFaceCamSizeMedium = 200.0;
const CGFloat CSFaceCamSizeLarge = 280.0;

static const CGFloat kMinDiameter = 100.0;
static const CGFloat kMaxDiameter = 380.0;
static const CGFloat kSnapThreshold = 10.0;
static const CGFloat kInsetPadding = 16.0;
static const CGFloat kControlsHeight = 34.0;

static CGFloat ClampDiameter(CGFloat d) {
    return MIN(MAX(d, kMinDiameter), kMaxDiameter);
}

static CGFloat ClampZoom(CGFloat z) {
    return MIN(MAX(z, 1.0), 2.5);
}

static NSSize BubbleSizeFor(CGFloat diameter, CSFaceCamShape shape) {
    CGFloat d = round(ClampDiameter(diameter));
    if (shape == CSFaceCamShapeWide) {
        return NSMakeSize(round(d * 1.33), d);
    }
    return NSMakeSize(d, d);
}

static CGFloat CornerRadiusFor(NSSize size, CSFaceCamShape shape) {
    switch (shape) {
        case CSFaceCamShapeCircle: return MIN(size.width, size.height) / 2.0;
        case CSFaceCamShapeRoundedSquare: return round(MIN(size.width, size.height) * 0.24);
        case CSFaceCamShapeWide: return round(MIN(size.width, size.height) * 0.16);
    }
}

static NSScreen *ScreenForPoint(NSPoint point) {
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect(point, screen.frame)) {
            return screen;
        }
    }
    return [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
}

#pragma mark - Companion Controls Panel

@interface FaceCamControlsPanel : NSPanel
@property (nonatomic, weak) FaceCamBubbleWindow *owner;
- (void)refresh;
@end

@interface CSFaceCamControlsView : NSView
@property (nonatomic, weak) FaceCamControlsPanel *panel;
@end

@implementation CSFaceCamControlsView
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)mouseDown:(NSEvent *)event {}
@end

@implementation FaceCamControlsPanel {
    CSButton *_small, *_medium, *_large;
    CSButton *_shape, *_mirror, *_border, *_close;
    NSTrackingArea *_tracking;
}

- (instancetype)initWithOwner:(FaceCamBubbleWindow *)owner {
    self = [super initWithContentRect:NSMakeRect(0, 0, 260.0, kControlsHeight)
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _owner = owner;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.becomesKeyOnlyIfNeeded = YES;
    self.sharingType = NSWindowSharingNone;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorIgnoresCycle;

    CSFaceCamControlsView *bar = [[CSFaceCamControlsView alloc] initWithFrame:NSMakeRect(0, 0, 260.0, kControlsHeight)];
    bar.panel = self;
    bar.wantsLayer = YES;
    bar.layer.backgroundColor = [CSTheme hudSurface].CGColor;
    bar.layer.cornerRadius = CSRadiusLarge;
    bar.layer.borderWidth = 1.0;
    bar.layer.borderColor = [CSTheme hudBorder].CGColor;
    self.contentView = bar;

    _small = [self makeButton:@"S" symbol:nil action:@selector(pickSmall:) width:28.0 tip:@"Small bubble (140 pt)"];
    _medium = [self makeButton:@"M" symbol:nil action:@selector(pickMedium:) width:28.0 tip:@"Medium bubble (200 pt)"];
    _large = [self makeButton:@"L" symbol:nil action:@selector(pickLarge:) width:28.0 tip:@"Large bubble (280 pt)"];
    _shape = [self makeButton:nil symbol:@"circle" action:@selector(cycleShape:) width:28.0 tip:@"Cycle shape (Circle / Square / Wide)"];
    _mirror = [self makeButton:nil symbol:@"arrow.left.and.right" action:@selector(toggleMirror:) width:28.0 tip:@"Mirror camera"];
    _border = [self makeButton:nil symbol:@"circle.inset.filled" action:@selector(cycleBorder:) width:28.0 tip:@"Cycle border style"];
    _close = [self makeButton:nil symbol:@"xmark" action:@selector(closeClicked:) width:28.0 tip:@"Hide face cam"];
    _close.kind = CSButtonKindGhost;

    CGFloat x = 6.0;
    for (CSButton *btn in @[_small, _medium, _large, _shape, _mirror, _border, _close]) {
        btn.frame = NSMakeRect(x, 3.0, NSWidth(btn.frame), 28.0);
        [bar addSubview:btn];
        x += NSWidth(btn.frame) + 4.0;
    }
    CGFloat totalWidth = x + 2.0;
    [self setContentSize:NSMakeSize(totalWidth, kControlsHeight)];
    bar.frame = NSMakeRect(0, 0, totalWidth, kControlsHeight);

    _tracking = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                             options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                               owner:self
                                            userInfo:nil];
    [bar addTrackingArea:_tracking];
    [self refresh];
    return self;
}

- (CSButton *)makeButton:(nullable NSString *)title symbol:(nullable NSString *)symbol action:(SEL)action width:(CGFloat)width tip:(NSString *)tip {
    CSButton *button = [CSButton buttonWithTitle:title symbol:symbol kind:CSButtonKindPlain target:self action:action];
    button.accentColor = [CSTheme videoAccent];
    button.onAccentColor = [CSTheme onVideoAccent];
    button.symbolSize = 11.5;
    button.frame = NSMakeRect(0, 0, width, 28.0);
    button.toolTip = tip;
    return button;
}

- (void)refresh {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner == nil) {
        return;
    }
    CGFloat d = owner.bubbleDiameter;
    _small.active = fabs(d - CSFaceCamSizeSmall) < 10.0;
    _medium.active = fabs(d - CSFaceCamSizeMedium) < 10.0;
    _large.active = fabs(d - CSFaceCamSizeLarge) < 10.0;

    NSString *shapeSym = owner.shape == CSFaceCamShapeCircle ? @"circle"
        : (owner.shape == CSFaceCamShapeRoundedSquare ? @"square" : @"rectangle");
    _shape.symbolName = shapeSym;
    _mirror.active = owner.mirrored;
    _border.active = owner.borderStyle != CSFaceCamBorderNone;
}

- (void)applyDiameter:(CGFloat)diameter {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner == nil) {
        return;
    }
    owner.bubbleDiameter = diameter;
    [CSPrefs setInteger:(NSInteger)round(owner.bubbleDiameter) forKey:CSFaceCamSizeKey];
    [self refresh];
    if (owner.onAppearanceChanged != nil) {
        owner.onAppearanceChanged();
    }
}

- (void)pickSmall:(id)sender { [self applyDiameter:CSFaceCamSizeSmall]; }
- (void)pickMedium:(id)sender { [self applyDiameter:CSFaceCamSizeMedium]; }
- (void)pickLarge:(id)sender { [self applyDiameter:CSFaceCamSizeLarge]; }

- (void)cycleShape:(id)sender {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner == nil) {
        return;
    }
    CSFaceCamShape next = (CSFaceCamShape)((owner.shape + 1) % 3);
    owner.shape = next;
    [CSPrefs setInteger:next forKey:CSFaceCamShapeKey];
    [self refresh];
    if (owner.onAppearanceChanged != nil) {
        owner.onAppearanceChanged();
    }
}

- (void)toggleMirror:(id)sender {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner == nil) {
        return;
    }
    owner.mirrored = !owner.mirrored;
    [CSPrefs setBool:owner.mirrored forKey:CSFaceCamMirroredKey];
    [self refresh];
    if (owner.onAppearanceChanged != nil) {
        owner.onAppearanceChanged();
    }
}

- (void)cycleBorder:(id)sender {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner == nil) {
        return;
    }
    CSFaceCamBorder next = (CSFaceCamBorder)((owner.borderStyle + 1) % 4);
    owner.borderStyle = next;
    [CSPrefs setInteger:next forKey:CSFaceCamBorderKey];
    [self refresh];
    if (owner.onAppearanceChanged != nil) {
        owner.onAppearanceChanged();
    }
}

- (void)closeClicked:(id)sender {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner.onRequestClose != nil) {
        owner.onRequestClose();
    }
}

@end

#pragma mark - Bubble Content View

@interface CSFaceCamBubbleView : NSView
@property (nonatomic, weak) FaceCamBubbleWindow *owner;
@property (nonatomic, strong) CALayer *clipLayer;
@property (nonatomic, strong) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic, strong) NSImageView *placeholderIcon;
- (void)updateAppearance;
- (void)setCameraActive:(BOOL)active;
@end

@interface FaceCamBubbleWindow ()
- (void)bubbleMouseEntered;
- (void)bubbleMouseExited;
- (void)bubbleDragBegan;
- (void)bubbleDragEnded;
- (void)bubbleResizeBegan;
- (void)bubbleResizeEnded;
- (void)positionControlsPanel;
- (void)positionResizeHandlePanel;
- (void)hideControlsPanel;
@end

#pragma mark - Resize Handle Panel (NSWindowSharingNone)

@interface FaceCamResizeHandlePanel : NSPanel
@property (nonatomic, weak) FaceCamBubbleWindow *owner;
@end

@interface CSFaceCamResizeView : NSView
@property (nonatomic, weak) FaceCamBubbleWindow *owner;
@end

@implementation CSFaceCamResizeView {
    BOOL _resizing;
    NSPoint _startMouse;
    CGFloat _startDiameter;
    BOOL _hovered;
}

- (instancetype)initWithFrame:(NSRect)frame owner:(FaceCamBubbleWindow *)owner {
    if ((self = [super initWithFrame:frame])) {
        _owner = owner;
        self.wantsLayer = YES;
        self.layer.cornerRadius = NSWidth(frame) / 2.0;
        self.layer.backgroundColor = [CSTheme hudSurface].CGColor;
        self.layer.borderWidth = 1.5;
        self.layer.borderColor = [CSTheme hudBorder].CGColor;

        NSImageView *icon = [NSImageView imageViewWithImage:[CSTheme tintedSymbol:@"arrow.up.left.and.arrow.down.right"
                                                                        pointSize:10.5
                                                                           weight:NSFontWeightSemibold
                                                                            color:[NSColor whiteColor]]];
        icon.frame = self.bounds;
        icon.imageAlignment = NSImageAlignCenter;
        [self addSubview:icon];

        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseEnteredAndExited | NSTrackingCursorUpdate |
                                                                    NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self
                                                          userInfo:nil]];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)cursorUpdate:(NSEvent *)event {
    [[NSCursor crosshairCursor] set];
}

- (void)mouseEntered:(NSEvent *)event {
    _hovered = YES;
    self.layer.borderColor = [CSTheme videoAccent].CGColor;
    [self.owner bubbleMouseEntered];
}

- (void)mouseExited:(NSEvent *)event {
    _hovered = NO;
    self.layer.borderColor = [CSTheme hudBorder].CGColor;
    if (!_resizing) {
        [self.owner bubbleMouseExited];
    }
}

- (void)mouseDown:(NSEvent *)event {
    _resizing = YES;
    _startMouse = [self.window convertPointToScreen:event.locationInWindow];
    _startDiameter = self.owner.bubbleDiameter;
    [self.owner bubbleResizeBegan];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_resizing || self.owner == nil) {
        return;
    }
    NSPoint now = [self.window convertPointToScreen:event.locationInWindow];
    CGFloat dx = now.x - _startMouse.x;
    CGFloat dy = now.y - _startMouse.y;
    // Dragging down-right grows the bubble; dragging up-left shrinks it.
    CGFloat delta = (dx - dy) * 0.9;
    self.owner.bubbleDiameter = _startDiameter + delta;
    [self.owner positionResizeHandlePanel];
    [self.owner positionControlsPanel];
}

- (void)mouseUp:(NSEvent *)event {
    if (!_resizing) {
        return;
    }
    _resizing = NO;
    [CSPrefs setInteger:(NSInteger)round(self.owner.bubbleDiameter) forKey:CSFaceCamSizeKey];
    if (self.owner.onAppearanceChanged != nil) {
        self.owner.onAppearanceChanged();
    }
    [self.owner bubbleResizeEnded];
}

@end

@implementation FaceCamResizeHandlePanel

- (instancetype)initWithOwner:(FaceCamBubbleWindow *)owner {
    CGFloat size = 24.0;
    self = [super initWithContentRect:NSMakeRect(0, 0, size, size)
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _owner = owner;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.becomesKeyOnlyIfNeeded = YES;
    self.sharingType = NSWindowSharingNone;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorIgnoresCycle;
    self.contentView = [[CSFaceCamResizeView alloc] initWithFrame:NSMakeRect(0, 0, size, size) owner:owner];
    return self;
}

@end

@implementation CSFaceCamBubbleView {
    BOOL _dragging;
    BOOL _resizing;
    NSPoint _dragStartMouse;
    NSPoint _dragStartOrigin;
    CGFloat _resizeStartDiameter;
}

- (instancetype)initWithFrame:(NSRect)frame owner:(FaceCamBubbleWindow *)owner {
    if ((self = [super initWithFrame:frame])) {
        _owner = owner;
        self.wantsLayer = YES;
        self.layer.backgroundColor = [NSColor clearColor].CGColor;

        _clipLayer = [CALayer layer];
        _clipLayer.masksToBounds = YES;
        _clipLayer.backgroundColor = [CSTheme hudSurface].CGColor;
        _clipLayer.frame = self.bounds;
        [self.layer addSublayer:_clipLayer];

        _placeholderIcon = [NSImageView imageViewWithImage:[CSTheme tintedSymbol:@"video.fill" pointSize:28.0 weight:NSFontWeightMedium
                                                                            color:[NSColor colorWithWhite:1.0 alpha:0.32]]];
        _placeholderIcon.imageScaling = NSImageScaleNone;
        [self addSubview:_placeholderIcon];

        _previewLayer = [[AVCaptureVideoPreviewLayer alloc] init];
        _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        _previewLayer.anchorPoint = CGPointMake(0.5, 0.5);
        _previewLayer.hidden = YES;
        [_clipLayer addSublayer:_previewLayer];

        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self
                                                          userInfo:nil]];
        [self updateAppearance];
    }
    return self;
}

- (BOOL)isPointInResizeZone:(NSPoint)localPoint {
    CGFloat w = NSWidth(self.bounds);
    return localPoint.x >= w - 26.0 && localPoint.y <= 26.0;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)cursorUpdate:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    if ([self isPointInResizeZone:p]) {
        [[NSCursor crosshairCursor] set];
    } else {
        [[NSCursor openHandCursor] set];
    }
}
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:[NSCursor openHandCursor]]; }

- (void)layout {
    [super layout];
    [self updateAppearance];
}

- (void)setCameraActive:(BOOL)active {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _previewLayer.hidden = !active;
    [CATransaction commit];
    _placeholderIcon.hidden = active;
}

- (void)updateAppearance {
    FaceCamBubbleWindow *owner = self.owner;
    if (owner == nil) {
        return;
    }
    NSRect bounds = self.bounds;
    CGFloat radius = CornerRadiusFor(bounds.size, owner.shape);
    CGFloat borderWidth = (owner.borderStyle == CSFaceCamBorderNone) ? 0.0 : 3.0;
    CGColorRef borderColor = NULL;
    switch (owner.borderStyle) {
        case CSFaceCamBorderNone: borderColor = [NSColor clearColor].CGColor; break;
        case CSFaceCamBorderWhite: borderColor = [NSColor colorWithWhite:1.0 alpha:0.92].CGColor; break;
        case CSFaceCamBorderCoral: borderColor = [CSTheme videoAccent].CGColor; break;
        case CSFaceCamBorderDark: borderColor = [CSTheme hudSurface].CGColor; break;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _clipLayer.frame = bounds;
    _clipLayer.cornerRadius = radius;
    _clipLayer.borderWidth = borderWidth;
    _clipLayer.borderColor = borderColor;

    _previewLayer.bounds = bounds;
    _previewLayer.position = CGPointMake(NSMidX(bounds), NSMidY(bounds));
    CGFloat zoom = ClampZoom(owner.zoomLevel);
    CGFloat sx = owner.mirrored ? -zoom : zoom;
    _previewLayer.transform = CATransform3DMakeScale(sx, zoom, 1.0);
    [CATransaction commit];

    CGFloat iconSize = 40.0;
    _placeholderIcon.frame = NSMakeRect(floor(NSMidX(bounds) - iconSize / 2.0), floor(NSMidY(bounds) - iconSize / 2.0), iconSize, iconSize);
}

- (void)mouseEntered:(NSEvent *)event {
    [self.owner bubbleMouseEntered];
}

- (void)mouseExited:(NSEvent *)event {
    [self.owner bubbleMouseExited];
}

- (void)mouseDown:(NSEvent *)event {
    if (event.clickCount == 2) {
        CGFloat d = self.owner.bubbleDiameter;
        CGFloat next = (d < CSFaceCamSizeMedium - 10.0) ? CSFaceCamSizeMedium
            : ((d < CSFaceCamSizeLarge - 10.0) ? CSFaceCamSizeLarge : CSFaceCamSizeSmall);
        self.owner.bubbleDiameter = next;
        [CSPrefs setInteger:(NSInteger)round(next) forKey:CSFaceCamSizeKey];
        if (self.owner.onAppearanceChanged != nil) {
            self.owner.onAppearanceChanged();
        }
        return;
    }
    NSPoint local = [self convertPoint:event.locationInWindow fromView:nil];
    if ([self isPointInResizeZone:local]) {
        _resizing = YES;
        _dragStartMouse = [self.window convertPointToScreen:event.locationInWindow];
        _resizeStartDiameter = self.owner.bubbleDiameter;
        [self.owner bubbleResizeBegan];
        return;
    }
    _dragging = YES;
    _dragStartMouse = [self.window convertPointToScreen:event.locationInWindow];
    _dragStartOrigin = self.window.frame.origin;
    [self.owner bubbleDragBegan];
}

- (void)mouseDragged:(NSEvent *)event {
    if (_resizing) {
        NSPoint currentMouse = [self.window convertPointToScreen:event.locationInWindow];
        CGFloat dx = currentMouse.x - _dragStartMouse.x;
        CGFloat dy = currentMouse.y - _dragStartMouse.y;
        self.owner.bubbleDiameter = _resizeStartDiameter + (dx - dy) * 0.9;
        [self.owner positionResizeHandlePanel];
        [self.owner positionControlsPanel];
        return;
    }
    if (!_dragging) {
        return;
    }
    NSPoint currentMouse = [self.window convertPointToScreen:event.locationInWindow];
    CGFloat dx = currentMouse.x - _dragStartMouse.x;
    CGFloat dy = currentMouse.y - _dragStartMouse.y;
    NSRect frame = self.window.frame;
    frame.origin = NSMakePoint(_dragStartOrigin.x + dx, _dragStartOrigin.y + dy);

    NSRect bounds = self.owner.constrainRect;
    if (!NSIsEmptyRect(bounds)) {
        NSRect inset = NSInsetRect(bounds, kInsetPadding, kInsetPadding);
        if (NSWidth(inset) >= NSWidth(frame) && NSHeight(inset) >= NSHeight(frame)) {
            if (fabs(NSMinX(frame) - NSMinX(inset)) <= kSnapThreshold) { frame.origin.x = NSMinX(inset); }
            if (fabs(NSMaxX(frame) - NSMaxX(inset)) <= kSnapThreshold) { frame.origin.x = NSMaxX(inset) - NSWidth(frame); }
            if (fabs(NSMinY(frame) - NSMinY(inset)) <= kSnapThreshold) { frame.origin.y = NSMinY(inset); }
            if (fabs(NSMaxY(frame) - NSMaxY(inset)) <= kSnapThreshold) { frame.origin.y = NSMaxY(inset) - NSHeight(frame); }
        }
    }
    [self.window setFrameOrigin:frame.origin];
}

- (void)mouseUp:(NSEvent *)event {
    if (_resizing) {
        _resizing = NO;
        [CSPrefs setInteger:(NSInteger)round(self.owner.bubbleDiameter) forKey:CSFaceCamSizeKey];
        if (self.owner.onAppearanceChanged != nil) {
            self.owner.onAppearanceChanged();
        }
        [self.owner bubbleResizeEnded];
        return;
    }
    if (!_dragging) {
        return;
    }
    _dragging = NO;
    [CSPrefs setString:NSStringFromPoint(self.window.frame.origin) forKey:CSFaceCamPositionKey];
    [self.owner bubbleDragEnded];
}

- (void)scrollWheel:(NSEvent *)event {
    CGFloat delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.6 : 6.0);
    if (fabs(delta) < 0.05) {
        return;
    }
    CGFloat next = ClampDiameter(self.owner.bubbleDiameter + delta);
    if (fabs(next - self.owner.bubbleDiameter) < 0.25) {
        return;
    }
    self.owner.bubbleDiameter = next;
    [CSPrefs setInteger:(NSInteger)round(next) forKey:CSFaceCamSizeKey];
    if (self.owner.onAppearanceChanged != nil) {
        self.owner.onAppearanceChanged();
    }
}

@end

#pragma mark - FaceCamBubbleWindow

@implementation FaceCamBubbleWindow {
    CSFaceCamBubbleView *_bubbleView;
    FaceCamControlsPanel *_controlsPanel;
    FaceCamResizeHandlePanel *_resizeHandlePanel;
    NSTimer *_hoverHideTimer;
    BOOL _isOverlay;
    BOOL _sessionRunning;

    dispatch_queue_t _cameraQueue;
    AVCaptureSession *_captureSession;
    AVCaptureDeviceInput *_currentInput;
}

- (instancetype)init {
    CGFloat diameter = ClampDiameter([CSPrefs integerForKey:CSFaceCamSizeKey] ?: CSFaceCamSizeMedium);
    CSFaceCamShape shape = (CSFaceCamShape)MIN(2, MAX(0, [CSPrefs integerForKey:CSFaceCamShapeKey]));
    NSSize size = BubbleSizeFor(diameter, shape);

    NSPoint origin = [FaceCamBubbleWindow initialOriginForSize:size];
    self = [super initWithContentRect:NSMakeRect(origin.x, origin.y, size.width, size.height)
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _bubbleDiameter = diameter;
    _shape = shape;
    _borderStyle = (CSFaceCamBorder)MIN(3, MAX(0, [CSPrefs integerForKey:CSFaceCamBorderKey]));
    _mirrored = [CSPrefs boolForKey:CSFaceCamMirroredKey];
    double savedZoom = [CSPrefs doubleForKey:CSFaceCamZoomKey];
    _zoomLevel = savedZoom > 0.0 ? ClampZoom(savedZoom) : 1.0;
    _cameraDeviceID = [CSPrefs stringForKey:CSCameraDeviceIDKey];
    _cameraQueue = dispatch_queue_create("com.choxieshoot.facecam", DISPATCH_QUEUE_SERIAL);

    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.becomesKeyOnlyIfNeeded = YES;
    self.sharingType = NSWindowSharingReadOnly;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorIgnoresCycle;

    _bubbleView = [[CSFaceCamBubbleView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height) owner:self];
    self.contentView = _bubbleView;

    _controlsPanel = [[FaceCamControlsPanel alloc] initWithOwner:self];
    _resizeHandlePanel = [[FaceCamResizeHandlePanel alloc] initWithOwner:self];
    [self setOverlayPresentation:YES];
    return self;
}

+ (NSPoint)initialOriginForSize:(NSSize)size {
    NSString *saved = [CSPrefs stringForKey:CSFaceCamPositionKey];
    if (saved.length > 0) {
        NSPoint pt = NSPointFromString(saved);
        NSRect testRect = NSMakeRect(pt.x, pt.y, size.width, size.height);
        for (NSScreen *screen in [NSScreen screens]) {
            if (NSIntersectsRect(NSInsetRect(screen.visibleFrame, 10.0, 10.0), testRect)) {
                return pt;
            }
        }
    }
    NSScreen *screen = ScreenForPoint([NSEvent mouseLocation]);
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);
    return NSMakePoint(floor(NSMinX(vis) + 32.0), floor(NSMinY(vis) + 32.0));
}

- (NSPanel *)controlsPanel { return _controlsPanel; }
- (NSPanel *)resizeHandlePanel { return _resizeHandlePanel; }

- (void)setOverlayPresentation:(BOOL)isOverlay {
    _isOverlay = isOverlay;
    NSWindowLevel level = isOverlay ? (NSPopUpMenuWindowLevel - 2) : NSStatusWindowLevel;
    self.level = level;
    _controlsPanel.level = level + 1;
    _resizeHandlePanel.level = level + 1;
}

- (void)resizeKeepingCenterAnimated:(BOOL)animated {
    NSSize targetSize = BubbleSizeFor(_bubbleDiameter, _shape);
    NSRect current = self.frame;
    NSPoint center = NSMakePoint(NSMidX(current), NSMidY(current));
    NSRect next = NSMakeRect(floor(center.x - targetSize.width / 2.0),
                             floor(center.y - targetSize.height / 2.0),
                             targetSize.width,
                             targetSize.height);
    NSScreen *screen = ScreenForPoint(center);
    if (screen != nil) {
        NSRect vis = screen.visibleFrame;
        next.origin.x = MIN(MAX(next.origin.x, NSMinX(vis) + 4.0), NSMaxX(vis) - NSWidth(next) - 4.0);
        next.origin.y = MIN(MAX(next.origin.y, NSMinY(vis) + 4.0), NSMaxY(vis) - NSHeight(next) - 4.0);
    }
    [self setFrame:next display:YES animate:animated];
    _bubbleView.frame = NSMakeRect(0, 0, NSWidth(next), NSHeight(next));
    [_bubbleView updateAppearance];
    [_controlsPanel refresh];
    if (_controlsPanel.isVisible) {
        [self positionControlsPanel];
    }
    if (_resizeHandlePanel.isVisible) {
        [self positionResizeHandlePanel];
    }
    [self invalidateShadow];
}

- (void)setBubbleDiameter:(CGFloat)bubbleDiameter {
    CGFloat clamped = ClampDiameter(bubbleDiameter);
    if (fabs(_bubbleDiameter - clamped) < 0.01) {
        return;
    }
    _bubbleDiameter = clamped;
    [self resizeKeepingCenterAnimated:NO];
}

- (void)setShape:(CSFaceCamShape)shape {
    if (_shape == shape) {
        return;
    }
    _shape = shape;
    [self resizeKeepingCenterAnimated:NO];
}

- (void)setBorderStyle:(CSFaceCamBorder)borderStyle {
    _borderStyle = borderStyle;
    [_bubbleView updateAppearance];
    [_controlsPanel refresh];
}

- (void)setMirrored:(BOOL)mirrored {
    _mirrored = mirrored;
    [_bubbleView updateAppearance];
    [_controlsPanel refresh];
}

- (void)setZoomLevel:(CGFloat)zoomLevel {
    _zoomLevel = ClampZoom(zoomLevel);
    [_bubbleView updateAppearance];
}

- (void)setCameraDeviceID:(nullable NSString *)cameraDeviceID {
    NSString *normalized = cameraDeviceID ?: @"";
    if ([_cameraDeviceID ?: @"" isEqualToString:normalized]) {
        return;
    }
    _cameraDeviceID = [normalized copy];
    if (_sessionRunning && getenv("CS_TEST_MODE") == NULL) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(_cameraQueue, ^{
            [weakSelf reconfigureCameraInputOnQueue:normalized];
        });
    }
}

- (void)constrainToRect:(NSRect)rect animated:(BOOL)animated {
    _constrainRect = rect;
    if (NSIsEmptyRect(rect)) {
        return;
    }
    NSRect frame = self.frame;
    NSRect safe = NSInsetRect(rect, kInsetPadding, kInsetPadding);
    NSPoint origin = frame.origin;
    if (NSWidth(safe) >= NSWidth(frame)) {
        origin.x = MIN(MAX(origin.x, NSMinX(safe)), NSMaxX(safe) - NSWidth(frame));
    } else {
        origin.x = floor(NSMidX(rect) - NSWidth(frame) / 2.0);
    }
    if (NSHeight(safe) >= NSHeight(frame)) {
        origin.y = MIN(MAX(origin.y, NSMinY(safe)), NSMaxY(safe) - NSHeight(frame));
    } else {
        origin.y = floor(NSMidY(rect) - NSHeight(frame) / 2.0);
    }
    if (!NSEqualPoints(origin, frame.origin)) {
        NSRect target = NSMakeRect(origin.x, origin.y, NSWidth(frame), NSHeight(frame));
        [self setFrame:target display:YES animate:animated];
        if (_controlsPanel.isVisible) {
            [self positionControlsPanel];
        }
    }
}

- (void)reloadFromPreferences {
    self.cameraDeviceID = [CSPrefs stringForKey:CSCameraDeviceIDKey];
    CGFloat d = [CSPrefs integerForKey:CSFaceCamSizeKey] ?: CSFaceCamSizeMedium;
    _bubbleDiameter = ClampDiameter(d);
    _shape = (CSFaceCamShape)MIN(2, MAX(0, [CSPrefs integerForKey:CSFaceCamShapeKey]));
    _borderStyle = (CSFaceCamBorder)MIN(3, MAX(0, [CSPrefs integerForKey:CSFaceCamBorderKey]));
    _mirrored = [CSPrefs boolForKey:CSFaceCamMirroredKey];
    double savedZoom = [CSPrefs doubleForKey:CSFaceCamZoomKey];
    _zoomLevel = savedZoom > 0.0 ? ClampZoom(savedZoom) : 1.0;
    [self resizeKeepingCenterAnimated:NO];
}

#pragma mark - Hover controls

- (void)cancelHoverTimer {
    [_hoverHideTimer invalidate];
    _hoverHideTimer = nil;
}

- (void)bubbleMouseEntered {
    [self cancelHoverTimer];
    [_controlsPanel refresh];
    [self positionControlsPanel];
    [self positionResizeHandlePanel];
    [_controlsPanel orderFrontRegardless];
    [_resizeHandlePanel orderFrontRegardless];
}

- (void)bubbleMouseExited {
    [self scheduleHoverHide];
}

- (void)scheduleHoverHide {
    [self cancelHoverTimer];
    __weak typeof(self) weakSelf = self;
    _hoverHideTimer = [NSTimer scheduledTimerWithTimeInterval:0.28 repeats:NO block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            return;
        }
        NSPoint mouse = [NSEvent mouseLocation];
        BOOL overBubble = NSPointInRect(mouse, NSInsetRect(self.frame, -6.0, -6.0));
        BOOL overControls = self->_controlsPanel.isVisible && NSPointInRect(mouse, NSInsetRect(self->_controlsPanel.frame, -6.0, -6.0));
        BOOL overResize = self->_resizeHandlePanel.isVisible && NSPointInRect(mouse, NSInsetRect(self->_resizeHandlePanel.frame, -8.0, -8.0));
        if (!overBubble && !overControls && !overResize) {
            [self hideControlsPanel];
        } else {
            [self scheduleHoverHide];
        }
    }];
}

- (void)bubbleDragBegan {
    [self cancelHoverTimer];
    [self hideControlsPanel];
}

- (void)bubbleDragEnded {
    if (NSPointInRect([NSEvent mouseLocation], self.frame)) {
        [self bubbleMouseEntered];
    }
}

- (void)bubbleResizeBegan {
    [self cancelHoverTimer];
    [self positionResizeHandlePanel];
    [_resizeHandlePanel orderFrontRegardless];
}

- (void)bubbleResizeEnded {
    [self scheduleHoverHide];
}

- (void)positionResizeHandlePanel {
    NSRect bubble = self.frame;
    CGFloat s = NSWidth(_resizeHandlePanel.frame);
    CGFloat inset = self.shape == CSFaceCamShapeCircle ? round(MIN(NSWidth(bubble), NSHeight(bubble)) * 0.12) : 6.0;
    CGFloat x = floor(NSMaxX(bubble) - inset - s * 0.5);
    CGFloat y = floor(NSMinY(bubble) + inset - s * 0.5);
    [_resizeHandlePanel setFrameOrigin:NSMakePoint(x, y)];
}

- (void)positionControlsPanel {
    NSRect bubble = self.frame;
    NSSize panelSize = _controlsPanel.frame.size;
    NSScreen *screen = ScreenForPoint(NSMakePoint(NSMidX(bubble), NSMidY(bubble)));
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);

    CGFloat x = floor(NSMidX(bubble) - panelSize.width / 2.0);
    x = MIN(MAX(x, NSMinX(vis) + 8.0), NSMaxX(vis) - panelSize.width - 8.0);
    CGFloat y = NSMinY(bubble) - panelSize.height - 8.0;
    if (y < NSMinY(vis) + 8.0) {
        y = NSMaxY(bubble) + 8.0;
    }
    [_controlsPanel setFrameOrigin:NSMakePoint(x, floor(y))];
}

- (void)hideControlsPanel {
    [self cancelHoverTimer];
    [_controlsPanel orderOut:nil];
    [_resizeHandlePanel orderOut:nil];
}

#pragma mark - Camera Session

- (nullable AVCaptureDevice *)deviceForIDOnQueue:(NSString *)deviceID {
    if (deviceID.length > 0) {
        AVCaptureDevice *device = [AVCaptureDevice deviceWithUniqueID:deviceID];
        if (device != nil && [device hasMediaType:AVMediaTypeVideo]) {
            return device;
        }
    }
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
}

- (void)reconfigureCameraInputOnQueue:(NSString *)deviceID {
    AVCaptureSession *session = _captureSession;
    if (session == nil) {
        return;
    }
    AVCaptureDevice *device = [self deviceForIDOnQueue:deviceID];
    if (device == nil) {
        return;
    }
    if (_currentInput != nil && [_currentInput.device.uniqueID isEqualToString:device.uniqueID]) {
        return;
    }
    NSError *error = nil;
    AVCaptureDeviceInput *newInput = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (newInput == nil) {
        return;
    }
    [session beginConfiguration];
    if (_currentInput != nil) {
        [session removeInput:_currentInput];
        _currentInput = nil;
    }
    if ([session canAddInput:newInput]) {
        [session addInput:newInput];
        _currentInput = newInput;
    }
    [session commitConfiguration];
}

- (void)startCamera {
    if (getenv("CS_TEST_MODE") != NULL) {
        return;
    }
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] != AVAuthorizationStatusAuthorized) {
        return;
    }
    if (_sessionRunning) {
        return;
    }
    _sessionRunning = YES;
    NSString *deviceID = self.cameraDeviceID ?: @"";
    __weak typeof(self) weakSelf = self;
    dispatch_async(_cameraQueue, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self->_sessionRunning) {
            return;
        }
        AVCaptureSession *session = [[AVCaptureSession alloc] init];
        if ([session canSetSessionPreset:AVCaptureSessionPreset640x480]) {
            session.sessionPreset = AVCaptureSessionPreset640x480;
        }
        self->_captureSession = session;
        [self reconfigureCameraInputOnQueue:deviceID];
        if (self->_currentInput == nil) {
            self->_captureSession = nil;
            self->_sessionRunning = NO;
            return;
        }
        [session startRunning];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) inner = weakSelf;
            if (inner == nil || !inner->_sessionRunning) {
                return;
            }
            inner->_bubbleView.previewLayer.session = session;
            [inner->_bubbleView setCameraActive:YES];
        });
    });
}

- (void)stopCamera {
    _sessionRunning = NO;
    [_bubbleView setCameraActive:NO];
    _bubbleView.previewLayer.session = nil;
    if (getenv("CS_TEST_MODE") != NULL) {
        return;
    }
    AVCaptureSession *session = _captureSession;
    _captureSession = nil;
    _currentInput = nil;
    if (session != nil) {
        dispatch_async(_cameraQueue, ^{
            if (session.isRunning) {
                [session stopRunning];
            }
        });
    }
}

- (void)dismissAll {
    [self hideControlsPanel];
    [self stopCamera];
    self.onRequestClose = nil;
    self.onAppearanceChanged = nil;
    [_controlsPanel close];
    [_resizeHandlePanel close];
    [self close];
}

- (void)dealloc {
    [_hoverHideTimer invalidate];
    if (_captureSession != nil && _captureSession.isRunning) {
        [_captureSession stopRunning];
    }
}

@end
