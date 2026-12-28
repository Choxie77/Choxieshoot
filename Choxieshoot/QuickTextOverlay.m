#import "QuickTextOverlay.h"
#import "CSControls.h"
#import "CSNotice.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kPillWidth = 304.0;
static const CGFloat kPillScanHeight = 44.0;
static const CGFloat kPillResultHeight = 72.0;
static const CGFloat kRegionPad = 4.0;

#pragma mark - Region highlight overlay view

@interface CSQuickTextRegionView : NSView
@property (nonatomic) BOOL scanning;
@property (nonatomic, strong, nullable) CSTextRecognitionResult *result;
@property (nonatomic, copy, nullable) void (^onCopyIndexes)(NSIndexSet *indexes, NSString *label);
@property (nonatomic, copy, nullable) void (^onHoverChanged)(BOOL hovering);
- (void)flashIndexes:(NSIndexSet *)indexes;
- (void)tearDown;
@end

@implementation CSQuickTextRegionView {
    NSInteger _hoveredIndex;
    BOOL _dragging;
    NSPoint _dragStart;
    NSRect _marqueeRect;
    NSIndexSet *_marqueeMatches;
    CAGradientLayer *_scanBeam;
    NSTimer *_flashTimer;
    CFTimeInterval _flashStart;
    CGFloat _flashProgress;
    NSIndexSet *_flashIndexes;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
        _hoveredIndex = NSNotFound;
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                            options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                              owner:self userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { (void)event; return YES; }

- (NSRect)contentBounds {
    return NSInsetRect(self.bounds, kRegionPad, kRegionPad);
}

- (void)setScanning:(BOOL)scanning {
    _scanning = scanning;
    if (scanning) {
        if (_scanBeam == nil) {
            CAGradientLayer *beam = [CAGradientLayer layer];
            __block NSColor *accent = nil;
            [CSTheme drawForView:self block:^{ accent = [CSTheme accent]; }];
            beam.colors = @[
                (id)[accent colorWithAlphaComponent:0.0].CGColor,
                (id)[accent colorWithAlphaComponent:0.20].CGColor,
                (id)[accent colorWithAlphaComponent:0.90].CGColor,
                (id)[accent colorWithAlphaComponent:0.20].CGColor,
                (id)[accent colorWithAlphaComponent:0.0].CGColor
            ];
            beam.locations = @[@0.0, @0.3, @0.5, @0.7, @1.0];
            beam.startPoint = CGPointMake(0.5, 0.0);
            beam.endPoint = CGPointMake(0.5, 1.0);
            _scanBeam = beam;
        }
        NSRect cb = [self contentBounds];
        CGFloat beamH = MIN(38.0, MAX(18.0, NSHeight(cb) * 0.45));
        _scanBeam.frame = CGRectMake(NSMinX(cb), NSMaxY(cb) - beamH, NSWidth(cb), beamH);
        [self.layer addSublayer:_scanBeam];
        [_scanBeam removeAllAnimations];
        BOOL reduceMotion = [NSWorkspace sharedWorkspace].accessibilityDisplayShouldReduceMotion;
        if (!reduceMotion && getenv("CS_TEST_MODE") == NULL) {
            CABasicAnimation *sweep = [CABasicAnimation animationWithKeyPath:@"position.y"];
            sweep.fromValue = @(NSMaxY(cb) - beamH * 0.5);
            sweep.toValue = @(NSMinY(cb) + beamH * 0.5);
            sweep.duration = 0.55;
            sweep.autoreverses = YES;
            sweep.repeatCount = HUGE_VALF;
            sweep.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [_scanBeam addAnimation:sweep forKey:@"quickSweep"];
        }
    } else {
        [_scanBeam removeAllAnimations];
        [_scanBeam removeFromSuperlayer];
    }
    [self setNeedsDisplay:YES];
}

- (void)flashIndexes:(NSIndexSet *)indexes {
    if (indexes.count == 0) return;
    [_flashTimer invalidate];
    _flashTimer = nil;
    _flashIndexes = [indexes copy];
    BOOL reduceMotion = [NSWorkspace sharedWorkspace].accessibilityDisplayShouldReduceMotion;
    if (reduceMotion || getenv("CS_TEST_MODE") != NULL) {
        _flashProgress = 0.0;
        _flashIndexes = nil;
        [self setNeedsDisplay:YES];
        return;
    }
    _flashProgress = 1.0;
    _flashStart = CACurrentMediaTime();
    __weak typeof(self) weakSelf = self;
    _flashTimer = [NSTimer timerWithTimeInterval:(1.0 / 60.0) repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) { [timer invalidate]; return; }
        CGFloat t = (CGFloat)((CACurrentMediaTime() - self->_flashStart) / 0.28);
        if (t >= 1.0) {
            self->_flashProgress = 0.0;
            self->_flashIndexes = nil;
            [timer invalidate];
            self->_flashTimer = nil;
        } else {
            self->_flashProgress = 1.0 - t;
        }
        [self setNeedsDisplay:YES];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_flashTimer forMode:NSRunLoopCommonModes];
}

- (NSInteger)observationIndexAtPoint:(NSPoint)pt {
    NSRect cb = [self contentBounds];
    NSArray<CSTextObservation *> *obs = self.result.observations;
    for (NSInteger i = (NSInteger)obs.count - 1; i >= 0; i--) {
        NSRect r = [obs[(NSUInteger)i] rectInBounds:cb];
        if (NSPointInRect(pt, NSInsetRect(r, -2.0, -2.0))) {
            return i;
        }
    }
    return NSNotFound;
}

- (void)resetCursorRects {
    [super resetCursorRects];
    if (self.result.observations.count > 0) {
        [self addCursorRect:[self contentBounds] cursor:[NSCursor crosshairCursor]];
    }
}

- (void)mouseEntered:(NSEvent *)event {
    (void)event;
    if (self.onHoverChanged) self.onHoverChanged(YES);
}

- (void)mouseExited:(NSEvent *)event {
    (void)event;
    if (_hoveredIndex != NSNotFound) {
        _hoveredIndex = NSNotFound;
        [self setNeedsDisplay:YES];
    }
    if (self.onHoverChanged) self.onHoverChanged(NO);
}

- (void)mouseMoved:(NSEvent *)event {
    if (self.result.observations.count == 0) return;
    NSPoint pt = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger idx = [self observationIndexAtPoint:pt];
    if (idx != _hoveredIndex) {
        _hoveredIndex = idx;
        if (idx != NSNotFound) {
            [[NSCursor pointingHandCursor] set];
        } else {
            [[NSCursor crosshairCursor] set];
        }
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseDown:(NSEvent *)event {
    if (self.result.observations.count == 0) return;
    _dragStart = [self convertPoint:event.locationInWindow fromView:nil];
    _dragging = NO;
    _marqueeRect = NSZeroRect;
    _marqueeMatches = nil;
}

- (void)mouseDragged:(NSEvent *)event {
    if (self.result.observations.count == 0) return;
    NSPoint cur = [self convertPoint:event.locationInWindow fromView:nil];
    if (!_dragging && hypot(cur.x - _dragStart.x, cur.y - _dragStart.y) < 4.0) return;
    _dragging = YES;
    _marqueeRect = NSMakeRect(MIN(_dragStart.x, cur.x), MIN(_dragStart.y, cur.y),
                              fabs(cur.x - _dragStart.x), fabs(cur.y - _dragStart.y));
    NSRect cb = [self contentBounds];
    NSMutableIndexSet *hits = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < self.result.observations.count; i++) {
        NSRect r = [self.result.observations[i] rectInBounds:cb];
        if (NSIntersectsRect(_marqueeRect, r)) [hits addIndex:i];
    }
    _marqueeMatches = hits;
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    if (self.result.observations.count == 0) return;
    if (_dragging) {
        NSIndexSet *hits = _marqueeMatches;
        _dragging = NO;
        _marqueeRect = NSZeroRect;
        _marqueeMatches = nil;
        [self setNeedsDisplay:YES];
        if (hits.count > 0 && self.onCopyIndexes != nil) {
            NSString *label = hits.count == 1
                ? @"Copied block"
                : [NSString stringWithFormat:@"Copied %lu blocks", (unsigned long)hits.count];
            self.onCopyIndexes(hits, label);
        }
        return;
    }
    NSPoint pt = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger idx = [self observationIndexAtPoint:pt];
    if (idx != NSNotFound && self.onCopyIndexes != nil) {
        self.onCopyIndexes([NSIndexSet indexSetWithIndex:(NSUInteger)idx], @"Copied block");
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    [CSTheme drawForView:self block:^{
        NSColor *accent = [CSTheme accent];
        NSRect cb = [self contentBounds];
        NSBezierPath *outer = [NSBezierPath bezierPathWithRoundedRect:cb xRadius:6.0 yRadius:6.0];
        if (self.scanning) {
            [[accent colorWithAlphaComponent:0.06] setFill];
            [outer fill];
            [[accent colorWithAlphaComponent:0.85] setStroke];
            outer.lineWidth = 1.5;
            [outer stroke];
            return;
        }

        // Subtle frame around captured area
        [[accent colorWithAlphaComponent:0.35] setStroke];
        outer.lineWidth = 1.0;
        [outer stroke];

        NSArray<CSTextObservation *> *obs = self.result.observations;
        for (NSUInteger i = 0; i < obs.count; i++) {
            NSRect r = [obs[i] rectInBounds:cb];
            NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:r xRadius:3.5 yRadius:3.5];
            BOOL hovered = (_hoveredIndex == (NSInteger)i);
            BOOL marqueeHit = (_dragging && [_marqueeMatches containsIndex:i]);
            BOOL flashing = (_flashProgress > 0.0 && [_flashIndexes containsIndex:i]);

            if (flashing) {
                CGFloat grow = (1.0 - _flashProgress) * 4.0;
                NSBezierPath *halo = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, -grow, -grow) xRadius:5.0 yRadius:5.0];
                [[accent colorWithAlphaComponent:_flashProgress * 0.45] setFill];
                [halo fill];
                [[[NSColor whiteColor] colorWithAlphaComponent:_flashProgress * 0.28] setFill];
                [pill fill];
                [accent setStroke];
                pill.lineWidth = 2.0;
                [pill stroke];
            } else if (hovered || marqueeHit) {
                [[accent colorWithAlphaComponent:0.26] setFill];
                [pill fill];
                [accent setStroke];
                pill.lineWidth = 2.2;
                [pill stroke];
            } else {
                [[accent colorWithAlphaComponent:0.14] setFill];
                [pill fill];
                [[accent colorWithAlphaComponent:0.82] setStroke];
                pill.lineWidth = 1.6;
                [pill stroke];
            }
        }

        for (CSBarcodeObservation *bc in self.result.barcodes) {
            NSRect r = [bc rectInBounds:cb];
            NSBezierPath *qb = [NSBezierPath bezierPathWithRoundedRect:r xRadius:5.0 yRadius:5.0];
            [[accent colorWithAlphaComponent:0.18] setFill];
            [qb fill];
            [accent setStroke];
            qb.lineWidth = 2.0;
            [qb stroke];
        }

        if (_dragging && !NSIsEmptyRect(_marqueeRect)) {
            NSBezierPath *m = [NSBezierPath bezierPathWithRoundedRect:_marqueeRect xRadius:3.5 yRadius:3.5];
            [[accent colorWithAlphaComponent:0.18] setFill];
            [m fill];
            [accent setStroke];
            m.lineWidth = 1.5;
            [m stroke];
        }
    }];
}

- (void)tearDown {
    [_flashTimer invalidate];
    _flashTimer = nil;
    [_scanBeam removeAllAnimations];
    [_scanBeam removeFromSuperlayer];
    _scanBeam = nil;
}

- (void)dealloc {
    [self tearDown];
}

@end

#pragma mark - Floating compact result pill view

@interface CSQuickTextPillView : NSView
@property (nonatomic, copy, nullable) void (^onHoverChanged)(BOOL hovering);
@property (nonatomic, copy, nullable) void (^onEdit)(void);
@property (nonatomic, copy, nullable) void (^onOpenURL)(void);
@property (nonatomic, copy, nullable) void (^onClose)(void);
- (void)showScanning;
- (void)showCopiedWithTitle:(NSString *)title preview:(NSString *)preview hasURL:(BOOL)hasURL;
@end

@implementation CSQuickTextPillView {
    NSView *_dot;
    NSImageView *_checkIcon;
    NSTextField *_titleLabel;
    NSTextField *_previewLabel;
    NSButton *_openBtn;
    NSButton *_editBtn;
    NSButton *_closeBtn;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        self.wantsLayer = YES;
        self.layer.cornerRadius = 12.0;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 1.0;

        __block NSColor *bg = nil, *border = nil, *accent = nil, *text = nil, *muted = nil;
        [CSTheme drawForView:self block:^{
            bg = [CSTheme hudSurface];
            border = [CSTheme hudBorder];
            accent = [CSTheme accent];
            text = [CSTheme text];
            muted = [CSTheme mutedText];
        }];
        self.layer.backgroundColor = bg.CGColor;
        self.layer.borderColor = border.CGColor;

        _dot = [[NSView alloc] initWithFrame:NSZeroRect];
        _dot.wantsLayer = YES;
        _dot.layer.cornerRadius = 4.0;
        _dot.layer.backgroundColor = accent.CGColor;
        [self addSubview:_dot];

        _checkIcon = [[NSImageView alloc] initWithFrame:NSZeroRect];
        _checkIcon.image = [CSTheme tintedSymbol:@"checkmark.circle.fill" pointSize:13.0 weight:NSFontWeightSemibold color:accent];
        _checkIcon.hidden = YES;
        [self addSubview:_checkIcon];

        _titleLabel = [CSControls labelWithString:@"Reading text…" size:12.5 weight:NSFontWeightSemibold color:text];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        _previewLabel = [CSControls labelWithString:@"" size:11.5 weight:NSFontWeightRegular color:[NSColor colorWithWhite:1.0 alpha:0.78]];
        _previewLabel.maximumNumberOfLines = 1;
        _previewLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _previewLabel.hidden = YES;
        [self addSubview:_previewLabel];

        _openBtn = [[NSButton alloc] initWithFrame:NSZeroRect];
        _openBtn.bordered = NO;
        _openBtn.title = @"Open";
        _openBtn.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightSemibold];
        _openBtn.contentTintColor = accent;
        _openBtn.target = self;
        _openBtn.action = @selector(openClicked:);
        _openBtn.hidden = YES;
        [self addSubview:_openBtn];

        _editBtn = [[NSButton alloc] initWithFrame:NSZeroRect];
        _editBtn.bordered = NO;
        _editBtn.title = @"Edit";
        _editBtn.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];
        _editBtn.contentTintColor = muted;
        _editBtn.target = self;
        _editBtn.action = @selector(editClicked:);
        _editBtn.toolTip = @"Open full Text & Screenshot Editor";
        _editBtn.hidden = YES;
        [self addSubview:_editBtn];

        _closeBtn = [[NSButton alloc] initWithFrame:NSZeroRect];
        _closeBtn.bordered = NO;
        _closeBtn.image = [CSTheme tintedSymbol:@"xmark" pointSize:10.5 weight:NSFontWeightMedium color:muted];
        _closeBtn.imagePosition = NSImageOnly;
        _closeBtn.target = self;
        _closeBtn.action = @selector(closeClicked:);
        _closeBtn.toolTip = @"Dismiss (Esc)";
        [self addSubview:_closeBtn];

        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                            options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                              owner:self userInfo:nil];
        [self addTrackingArea:area];
        [self layoutSubviews];
    }
    return self;
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutSubviews];
}

- (void)layoutSubviews {
    CGFloat w = NSWidth(self.bounds);
    CGFloat h = NSHeight(self.bounds);
    BOOL compact = (h < 56.0);

    if (compact) {
        _dot.frame = NSMakeRect(13.0, floor((h - 8.0) * 0.5), 8.0, 8.0);
        _checkIcon.frame = NSMakeRect(12.0, floor((h - 15.0) * 0.5), 15.0, 15.0);
        _closeBtn.frame = NSMakeRect(w - 28.0, floor((h - 20.0) * 0.5), 20.0, 20.0);
        _titleLabel.frame = NSMakeRect(28.0, floor((h - 17.0) * 0.5), w - 62.0, 17.0);
        _previewLabel.hidden = YES;
        _openBtn.hidden = YES;
        _editBtn.hidden = YES;
    } else {
        CGFloat topY = h - 29.0;
        _dot.frame = NSMakeRect(13.0, topY + 5.0, 8.0, 8.0);
        _checkIcon.frame = NSMakeRect(12.0, topY + 2.0, 15.0, 15.0);
        _closeBtn.frame = NSMakeRect(w - 26.0, topY, 20.0, 20.0);
        CGFloat rightX = NSMinX(_closeBtn.frame) - 4.0;
        if (!_editBtn.hidden) {
            _editBtn.frame = NSMakeRect(rightX - 32.0, topY, 30.0, 20.0);
            rightX = NSMinX(_editBtn.frame) - 4.0;
        }
        if (!_openBtn.hidden) {
            _openBtn.frame = NSMakeRect(rightX - 38.0, topY, 36.0, 20.0);
            rightX = NSMinX(_openBtn.frame) - 4.0;
        }
        _titleLabel.frame = NSMakeRect(32.0, topY + 1.0, MAX(80.0, rightX - 36.0), 18.0);
        _previewLabel.frame = NSMakeRect(13.0, 12.0, w - 26.0, 18.0);
    }
}

- (void)showScanning {
    _dot.hidden = NO;
    _checkIcon.hidden = YES;
    _titleLabel.stringValue = @"Reading text…";
    _previewLabel.hidden = YES;
    _openBtn.hidden = YES;
    _editBtn.hidden = YES;
    [self layoutSubviews];
}

- (void)showCopiedWithTitle:(NSString *)title preview:(NSString *)preview hasURL:(BOOL)hasURL {
    _dot.hidden = YES;
    _checkIcon.hidden = NO;
    _titleLabel.stringValue = title ?: @"Copied";
    NSString *flat = [[preview ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]
                      componentsJoinedByString:@" "];
    _previewLabel.stringValue = [flat stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    _previewLabel.hidden = NO;
    _openBtn.hidden = !hasURL;
    _editBtn.hidden = NO;
    [self layoutSubviews];
}

- (void)mouseEntered:(NSEvent *)event { (void)event; if (self.onHoverChanged) self.onHoverChanged(YES); }
- (void)mouseExited:(NSEvent *)event { (void)event; if (self.onHoverChanged) self.onHoverChanged(NO); }
- (void)openClicked:(id)sender { (void)sender; if (self.onOpenURL) self.onOpenURL(); }
- (void)editClicked:(id)sender { (void)sender; if (self.onEdit) self.onEdit(); }
- (void)closeClicked:(id)sender { (void)sender; if (self.onClose) self.onClose(); }

@end

#pragma mark - QuickTextOverlay controller

@implementation QuickTextOverlay {
    NSRect _screenRect;
    NSImage *_image;
    NSPanel *_regionPanel;
    CSQuickTextRegionView *_regionView;
    NSPanel *_pillPanel;
    CSQuickTextPillView *_pillView;
    CSTextRecognitionResult *_result;
    NSTimer *_dismissTimer;
    id _clickMonitor;
    id _keyMonitor;
    BOOL _hovering;
    BOOL _dismissed;
    NSUInteger _hoverCount;
}

- (instancetype)initWithScreenRect:(NSRect)screenRect image:(NSImage *)image {
    if ((self = [super init])) {
        _screenRect = screenRect;
        _image = image;
        [self buildPanels];
    }
    return self;
}

- (BOOL)isVisible {
    return !_dismissed && (_pillPanel.isVisible || _regionPanel.isVisible);
}

- (NSPanel *)makeOverlayPanelWithFrame:(NSRect)frame hasShadow:(BOOL)shadow {
    NSPanel *p = [[NSPanel alloc] initWithContentRect:frame
                                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                              backing:NSBackingStoreBuffered defer:NO];
    p.level = NSStatusWindowLevel;
    p.opaque = NO;
    p.backgroundColor = [NSColor clearColor];
    p.hasShadow = shadow;
    p.hidesOnDeactivate = NO;
    p.releasedWhenClosed = NO;
    p.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    p.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                           NSWindowCollectionBehaviorFullScreenAuxiliary |
                           NSWindowCollectionBehaviorTransient;
    return p;
}

- (NSRect)pillFrameForHeight:(CGFloat)pillH {
    NSScreen *screen = nil;
    NSPoint center = NSMakePoint(NSMidX(_screenRect), NSMidY(_screenRect));
    for (NSScreen *s in [NSScreen screens]) {
        if (NSPointInRect(center, s.frame)) { screen = s; break; }
    }
    if (screen == nil) screen = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSRect safe = NSInsetRect(screen.visibleFrame, 12.0, 12.0);
    CGFloat x = floor(NSMidX(_screenRect) - kPillWidth * 0.5);
    if (x < NSMinX(safe)) x = NSMinX(safe);
    if (x + kPillWidth > NSMaxX(safe)) x = NSMaxX(safe) - kPillWidth;
    CGFloat y = NSMinY(_screenRect) - pillH - 10.0;
    if (y < NSMinY(safe)) {
        y = NSMaxY(_screenRect) + 10.0;
    }
    if (y + pillH > NSMaxY(safe)) {
        y = NSMaxY(safe) - pillH;
    }
    return NSMakeRect(x, floor(y), kPillWidth, pillH);
}

- (void)buildPanels {
    NSRect regionFrame = NSInsetRect(_screenRect, -kRegionPad, -kRegionPad);
    _regionPanel = [self makeOverlayPanelWithFrame:regionFrame hasShadow:NO];
    _regionView = [[CSQuickTextRegionView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(regionFrame), NSHeight(regionFrame))];
    __weak typeof(self) weakSelf = self;
    _regionView.onCopyIndexes = ^(NSIndexSet *indexes, NSString *label) {
        [weakSelf copyObservationIndexes:indexes titlePrefix:label];
    };
    _regionView.onHoverChanged = ^(BOOL entering) {
        [weakSelf adjustHover:entering];
    };
    _regionPanel.contentView = _regionView;

    _pillPanel = [self makeOverlayPanelWithFrame:[self pillFrameForHeight:kPillScanHeight] hasShadow:YES];
    _pillView = [[CSQuickTextPillView alloc] initWithFrame:NSMakeRect(0, 0, kPillWidth, kPillScanHeight)];
    _pillView.onHoverChanged = ^(BOOL entering) {
        [weakSelf adjustHover:entering];
    };
    _pillView.onEdit = ^{ [weakSelf openInEditorClicked]; };
    _pillView.onOpenURL = ^{ [weakSelf openBarcodeURLClicked]; };
    _pillView.onClose = ^{ [weakSelf dismiss]; };
    _pillPanel.contentView = _pillView;
}

- (void)adjustHover:(BOOL)entering {
    if (entering) {
        _hoverCount++;
    } else if (_hoverCount > 0) {
        _hoverCount--;
    }
    _hovering = (_hoverCount > 0);
    if (_hovering) {
        [_dismissTimer invalidate];
        _dismissTimer = nil;
    } else if (_result != nil && !_dismissed) {
        [self scheduleDismissAfter:1.8];
    }
}

- (void)startAndPresent {
    _dismissed = NO;
    _regionView.scanning = YES;
    [_pillView showScanning];
    [_regionPanel orderFrontRegardless];
    [_pillPanel orderFrontRegardless];
    [self installMonitors];

    __weak typeof(self) weakSelf = self;
    [TextRecognizer recognizeQuickTextInImage:_image completion:^(CSTextRecognitionResult * _Nullable result, NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_dismissed) return;
        self->_regionView.scanning = NO;
        NSString *trimmed = [result.fullText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (error != nil || (trimmed.length == 0 && result.barcodes.count == 0)) {
            [self dismiss];
            [CSNotice showMessage:@"No text found"];
            return;
        }
        [self presentRecognizedResult:result autoCopy:YES];
    }];
}

- (void)presentRecognizedResult:(CSTextRecognitionResult *)result autoCopy:(BOOL)autoCopy {
    _result = result;
    _regionView.result = result;
    [_regionView setNeedsDisplay:YES];

    NSString *textToCopy = @"";
    NSString *title = @"Copied";
    BOOL hasBarcodeURL = (result.barcodes.firstObject.isURL == YES);

    if (result.observations.count > 0) {
        NSIndexSet *all = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, result.observations.count)];
        CSOCRFormatMode fmt = (CSOCRFormatMode)[CSPrefs integerForKey:CSOCRFormatModeKey];
        textToCopy = [result formattedTextForObservationIndexes:all
                                                        format:fmt
                                                        filter:CSOCRExtractFilterAll
                                                 caseTransform:CSOCRCaseTransformOriginal];
        NSUInteger words = [self wordCountInString:textToCopy];
        title = [NSString stringWithFormat:@"Copied · %lu %@", (unsigned long)words, words == 1 ? @"word" : @"words"];
        if (autoCopy && textToCopy.length > 0) {
            [self writePasteboard:textToCopy];
            [_regionView flashIndexes:all];
        }
    } else if (result.barcodes.firstObject != nil) {
        textToCopy = result.barcodes.firstObject.payload ?: @"";
        title = [NSString stringWithFormat:@"%@ Copied", result.barcodes.firstObject.symbology ?: @"QR"];
        if (autoCopy && textToCopy.length > 0) {
            [self writePasteboard:textToCopy];
        }
    }

    [_pillPanel setFrame:[self pillFrameForHeight:kPillResultHeight] display:YES animate:NO];
    [_pillView showCopiedWithTitle:title preview:textToCopy hasURL:hasBarcodeURL];
    if (!_hovering) {
        [self scheduleDismissAfter:3.2];
    }
}

- (void)copyObservationIndexes:(NSIndexSet *)indexes titlePrefix:(NSString *)prefix {
    if (_result == nil || indexes.count == 0) return;
    CSOCRFormatMode fmt = (CSOCRFormatMode)[CSPrefs integerForKey:CSOCRFormatModeKey];
    NSString *text = [_result formattedTextForObservationIndexes:indexes
                                                          format:fmt
                                                          filter:CSOCRExtractFilterAll
                                                   caseTransform:CSOCRCaseTransformOriginal];
    if (text.length == 0) return;
    [self writePasteboard:text];
    [_regionView flashIndexes:indexes];
    [_pillView showCopiedWithTitle:prefix preview:text hasURL:(_result.barcodes.firstObject.isURL == YES)];
    if (!_hovering) {
        [self scheduleDismissAfter:2.6];
    }
}

- (void)writePasteboard:(NSString *)text {
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:text forType:NSPasteboardTypeString];
}

- (NSUInteger)wordCountInString:(NSString *)str {
    NSString *t = [str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return 0;
    NSUInteger count = 0;
    for (NSString *p in [t componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (p.length > 0) count++;
    }
    return count;
}

- (void)openBarcodeURLClicked {
    CSBarcodeObservation *bc = _result.barcodes.firstObject;
    if (!bc.isURL) return;
    NSURL *url = [NSURL URLWithString:[bc.payload stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
    if (url != nil) {
        [[NSWorkspace sharedWorkspace] openURL:url];
        [self dismiss];
    }
}

- (void)openInEditorClicked {
    NSImage *img = _image;
    NSRect rect = _screenRect;
    CSTextRecognitionResult *res = _result;
    void (^cb)(NSImage *, NSRect, CSTextRecognitionResult *) = self.onOpenInEditor;
    [self dismiss];
    if (cb != nil) {
        cb(img, rect, res);
    }
}

- (void)scheduleDismissAfter:(NSTimeInterval)seconds {
    [_dismissTimer invalidate];
    _dismissTimer = nil;
    if (getenv("CS_TEST_MODE") != NULL) return;
    __weak typeof(self) weakSelf = self;
    _dismissTimer = [NSTimer scheduledTimerWithTimeInterval:seconds repeats:NO block:^(NSTimer *timer) {
        (void)timer;
        [weakSelf fadeOutAndDismiss];
    }];
}

- (void)fadeOutAndDismiss {
    if (_dismissed) return;
    if (_hovering) return;
    __weak typeof(self) weakSelf = self;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.16;
        _regionPanel.animator.alphaValue = 0.0;
        _pillPanel.animator.alphaValue = 0.0;
    } completionHandler:^{
        [weakSelf dismiss];
    }];
}

- (void)installMonitors {
    [self removeMonitors];
    if (getenv("CS_TEST_MODE") != NULL) return;
    __weak typeof(self) weakSelf = self;
    _clickMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown)
                                                           handler:^(NSEvent *event) {
        (void)event;
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_dismissed) return;
        NSPoint loc = [NSEvent mouseLocation];
        if (!NSPointInRect(loc, self->_regionPanel.frame) && !NSPointInRect(loc, self->_pillPanel.frame)) {
            [self dismiss];
        }
    }];
    _keyMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskKeyDown
                                                         handler:^(NSEvent *event) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_dismissed) return;
        if (event.keyCode == 53) {
            [self dismiss];
        }
    }];
}

- (void)removeMonitors {
    if (_clickMonitor != nil) { [NSEvent removeMonitor:_clickMonitor]; _clickMonitor = nil; }
    if (_keyMonitor != nil) { [NSEvent removeMonitor:_keyMonitor]; _keyMonitor = nil; }
}

- (void)dismiss {
    if (_dismissed) return;
    _dismissed = YES;
    [_dismissTimer invalidate];
    _dismissTimer = nil;
    [self removeMonitors];
    [_regionView tearDown];
    [_regionPanel orderOut:nil];
    [_pillPanel orderOut:nil];
    _regionPanel = nil;
    _pillPanel = nil;
    if (self.onClose != nil) {
        void (^cb)(void) = self.onClose;
        self.onClose = nil;
        cb();
    }
}

- (void)dealloc {
    [self dismiss];
}

#pragma mark - Testing helpers

- (void)presentResultForTesting:(CSTextRecognitionResult *)result {
    _dismissed = NO;
    _regionView.scanning = NO;
    [self presentRecognizedResult:result autoCopy:NO];
}

- (NSView *)regionOverlayViewForTesting {
    return _regionView;
}

- (NSView *)resultPillViewForTesting {
    return _pillView;
}

@end
