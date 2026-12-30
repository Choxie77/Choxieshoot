#import "LauncherWindow.h"
#import "AppDelegate.h"
#import "CSControls.h"
#import "CSShortcut.h"
#import "CSTheme.h"

static const CGFloat kWidth = 440.0;
static const CGFloat kPad = 20.0;

#pragma mark - Precision Command Deck Tiles

@interface CSLauncherDeckTile : NSButton
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *symbolName;
@property (nonatomic, copy, nullable) NSString *shortcutHint;
@property (nonatomic, strong, nullable) NSColor *tileFill;
@property (nonatomic, strong, nullable) NSColor *tileForeground;
@property (nonatomic, strong, nullable) NSColor *tileBorder;
@property (nonatomic) BOOL isHero;
@property (nonatomic) BOOL isStudioBar;
@property (nonatomic, strong, nullable) NSColor *studioAccent;
@property (nonatomic) BOOL hovered;
@end

@implementation CSLauncherDeckTile

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.bordered = NO;
        self.title = @"";
        _subtitle = @"";
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                            options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                              owner:self
                                                           userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)setHovered:(BOOL)hovered { _hovered = hovered; self.needsDisplay = YES; }
- (void)setHighlighted:(BOOL)flag { [super setHighlighted:flag]; self.needsDisplay = YES; }
- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NO; }
- (void)viewDidMoveToWindow { [super viewDidMoveToWindow]; self.hovered = NO; }

- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{
        BOOL dark = [CSTheme isDark];
        BOOL enabled = self.isEnabled;
        NSRect rect = NSInsetRect(self.bounds, 0.5, 0.5);
        CGFloat radius = self.isHero ? 12.0 : 10.0;
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius];

        NSColor *baseFill = self.tileFill ?: [CSTheme elevatedSurface];
        NSColor *fg = self.tileForeground ?: [CSTheme text];
        NSColor *subFg = self.isHero
            ? [fg colorWithAlphaComponent:dark ? 0.80 : 0.88]
            : [CSTheme mutedText];
        NSColor *stroke = self.tileBorder ?: [CSTheme border];

        if (self.isHero) {
            if (!enabled) {
                baseFill = [baseFill colorWithAlphaComponent:0.40];
                fg = [fg colorWithAlphaComponent:0.60];
                subFg = [subFg colorWithAlphaComponent:0.50];
            } else if (self.isHighlighted) {
                baseFill = [baseFill blendedColorWithFraction:0.16 ofColor:[NSColor blackColor]];
            } else if (self.hovered) {
                baseFill = [baseFill blendedColorWithFraction:0.09 ofColor:[NSColor whiteColor]];
            }
            stroke = [[NSColor whiteColor] colorWithAlphaComponent:dark ? 0.18 : 0.24];
        } else if (self.isStudioBar) {
            NSColor *acc = self.studioAccent ?: [CSTheme accent];
            CGFloat alpha = self.isHighlighted ? (dark ? 0.28 : 0.20) : (self.hovered ? (dark ? 0.22 : 0.15) : (dark ? 0.14 : 0.10));
            baseFill = [acc colorWithAlphaComponent:alpha];
            stroke = [acc colorWithAlphaComponent:self.hovered ? 0.85 : 0.55];
            fg = dark ? [acc blendedColorWithFraction:0.36 ofColor:[NSColor whiteColor]] : acc;
            subFg = [CSTheme text];
            subFg = [subFg colorWithAlphaComponent:dark ? 0.78 : 0.72];
        } else {
            if (self.isHighlighted) {
                baseFill = [CSTheme hoverBackground];
                stroke = [CSTheme border];
            } else if (self.hovered && enabled) {
                baseFill = [CSTheme hoverBackground];
                stroke = [[CSTheme text] colorWithAlphaComponent:dark ? 0.26 : 0.24];
            }
        }

        [baseFill setFill];
        [path fill];

        // Crisp machined top specular hairline (NSButton is flipped: y=0 is top!)
        NSBezierPath *spec = [NSBezierPath bezierPath];
        CGFloat inset = radius * 0.75;
        CGFloat topY = self.isFlipped ? 1.5 : (NSMaxY(self.bounds) - 1.5);
        [spec moveToPoint:NSMakePoint(inset, topY)];
        [spec lineToPoint:NSMakePoint(NSWidth(self.bounds) - inset, topY)];
        spec.lineWidth = 1.0;
        [[[NSColor whiteColor] colorWithAlphaComponent:self.isHero ? 0.30 : (dark ? 0.09 : 0.78)] setStroke];
        [spec stroke];

        path.lineWidth = self.isStudioBar ? 1.2 : 1.0;
        [stroke setStroke];
        [path stroke];

        if (!enabled && !self.isHero) {
            fg = [fg colorWithAlphaComponent:0.52];
            subFg = [subFg colorWithAlphaComponent:0.52];
        }

        CGFloat h = NSHeight(self.bounds);
        if (self.isHero) {
            // Hero card (flipped coords): icon top-left, shortcut pill top-right, title + subtitle bottom-left
            if (self.symbolName.length > 0) {
                NSImage *icon = [CSTheme tintedSymbol:self.symbolName pointSize:18.0 weight:NSFontWeightSemibold color:fg];
                if (icon != nil) {
                    [icon drawInRect:NSMakeRect(14.0, 12.0, icon.size.width, icon.size.height)
                            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
                }
            }
            if (self.shortcutHint.length > 0) {
                NSFont *kf = [NSFont monospacedSystemFontOfSize:10.5 weight:NSFontWeightSemibold];
                NSSize ks = [self.shortcutHint sizeWithAttributes:@{NSFontAttributeName: kf}];
                CGFloat pw = ks.width + 12.0, ph = 20.0;
                NSRect pill = NSMakeRect(NSWidth(self.bounds) - 13.0 - pw, 12.0, pw, ph);
                [[fg colorWithAlphaComponent:dark ? 0.14 : 0.22] setFill];
                [[NSBezierPath bezierPathWithRoundedRect:pill xRadius:5.0 yRadius:5.0] fill];
                [self.shortcutHint drawAtPoint:NSMakePoint(round(NSMidX(pill) - ks.width / 2.0), round(NSMidY(pill) - ks.height / 2.0))
                                withAttributes:@{NSFontAttributeName: kf, NSForegroundColorAttributeName: fg}];
            }
            NSFont *tf = [NSFont systemFontOfSize:14.5 weight:NSFontWeightSemibold];
            NSFont *sf = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
            NSSize ts = [self.title sizeWithAttributes:@{NSFontAttributeName: tf}];
            NSSize ss = [self.subtitle sizeWithAttributes:@{NSFontAttributeName: sf}];
            [self.subtitle drawAtPoint:NSMakePoint(14.0, h - 11.0 - ss.height)
                        withAttributes:@{NSFontAttributeName: sf, NSForegroundColorAttributeName: subFg}];
            [self.title drawAtPoint:NSMakePoint(14.0, h - 11.0 - ss.height - 2.0 - ts.height)
                     withAttributes:@{NSFontAttributeName: tf, NSForegroundColorAttributeName: fg}];
        } else if (self.isStudioBar) {
            CGFloat textX = 46.0;
            if (self.symbolName.length > 0) {
                NSImage *icon = [CSTheme tintedSymbol:self.symbolName pointSize:16.0 weight:NSFontWeightSemibold color:fg];
                if (icon != nil) {
                    [icon drawInRect:NSMakeRect(15.0, round((h - icon.size.height) / 2.0), icon.size.width, icon.size.height)
                            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
                }
            }
            NSFont *tf = [NSFont systemFontOfSize:13.0 weight:NSFontWeightSemibold];
            NSFont *sf = [NSFont systemFontOfSize:11.0 weight:NSFontWeightRegular];
            NSSize ts = [self.title sizeWithAttributes:@{NSFontAttributeName: tf}];
            NSSize ss = [self.subtitle sizeWithAttributes:@{NSFontAttributeName: sf}];
            CGFloat blockH = ts.height + 2.0 + ss.height;
            CGFloat startY = floor((h - blockH) / 2.0);
            [self.title drawAtPoint:NSMakePoint(textX, startY)
                     withAttributes:@{NSFontAttributeName: tf, NSForegroundColorAttributeName: fg}];
            [self.subtitle drawAtPoint:NSMakePoint(textX, startY + ts.height + 2.0)
                        withAttributes:@{NSFontAttributeName: sf, NSForegroundColorAttributeName: subFg}];
            NSImage *chev = [CSTheme tintedSymbol:@"chevron.right" pointSize:11.0 weight:NSFontWeightSemibold color:fg];
            if (chev != nil) {
                [chev drawInRect:NSMakeRect(NSWidth(self.bounds) - 16.0 - chev.size.width, round((h - chev.size.height) / 2.0), chev.size.width, chev.size.height)
                        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
            }
        } else {
            // 2x2 quick mode tile (flipped coords: title above subtitle)
            CGFloat textX = 40.0;
            if (self.symbolName.length > 0) {
                NSImage *icon = [CSTheme tintedSymbol:self.symbolName pointSize:14.0 weight:NSFontWeightMedium color:fg];
                if (icon != nil) {
                    [icon drawInRect:NSMakeRect(13.0, round((h - icon.size.height) / 2.0), icon.size.width, icon.size.height)
                            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
                }
            }
            NSFont *tf = [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold];
            NSFont *sf = [NSFont systemFontOfSize:11.0 weight:NSFontWeightRegular];
            NSSize ts = [self.title sizeWithAttributes:@{NSFontAttributeName: tf}];
            NSSize ss = [self.subtitle sizeWithAttributes:@{NSFontAttributeName: sf}];
            CGFloat blockH = ts.height + 1.5 + ss.height;
            CGFloat startY = floor((h - blockH) / 2.0);
            [self.title drawAtPoint:NSMakePoint(textX, startY)
                     withAttributes:@{NSFontAttributeName: tf, NSForegroundColorAttributeName: fg}];
            [self.subtitle drawAtPoint:NSMakePoint(textX, startY + ts.height + 1.5)
                        withAttributes:@{NSFontAttributeName: sf, NSForegroundColorAttributeName: subFg}];
            if (self.shortcutHint.length > 0) {
                NSFont *kf = [NSFont monospacedSystemFontOfSize:10.0 weight:NSFontWeightMedium];
                NSSize ks = [self.shortcutHint sizeWithAttributes:@{NSFontAttributeName: kf}];
                CGFloat pw = ks.width + 8.0, ph = 18.0;
                NSRect pill = NSMakeRect(NSWidth(self.bounds) - 10.0 - pw, round((h - ph) / 2.0), pw, ph);
                [[CSTheme pillSurface] setFill];
                [[NSBezierPath bezierPathWithRoundedRect:pill xRadius:4.0 yRadius:4.0] fill];
                [[CSTheme subtleBorder] setStroke];
                [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(pill, 0.5, 0.5) xRadius:4.0 yRadius:4.0] stroke];
                [self.shortcutHint drawAtPoint:NSMakePoint(round(NSMidX(pill) - ks.width / 2.0), round(NSMidY(pill) - ks.height / 2.0))
                                withAttributes:@{NSFontAttributeName: kf, NSForegroundColorAttributeName: [CSTheme mutedText]}];
            }
        }
    }];
}

- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)drawFocusRingMask {
    CGFloat radius = self.isHero ? 12.0 : 10.0;
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:radius yRadius:radius] fill];
}

@end

#pragma mark - LauncherWindow

@implementation LauncherWindow {
    __weak id _target;
    NSInteger _delay;
    NSInteger _granted;  // -1 until known
    NSView *_permissionCard;
}

- (instancetype)initWithTarget:(id)target delaySeconds:(NSInteger)delaySeconds {
    self = [super initWithContentRect:NSMakeRect(0, 0, kWidth, 340.0)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _target = target;
    _delay = delaySeconds;
    _granted = -1;
    self.title = @"Choxieshoot";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.hidesOnDeactivate = NO;
    self.floatingPanel = NO;
    self.releasedWhenClosed = NO;
    self.movableByWindowBackground = YES;
    self.backgroundColor = [CSTheme surface];
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace;
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }

- (NSString *)hintFor:(CSHotKeyAction)action {
    return [[CSShortcut shortcutForAction:action] displayString] ?: @"";
}

- (void)setPermissionGranted:(BOOL)granted {
    if (_granted == (NSInteger)granted) {
        return;
    }
    _granted = granted;
    [self build];
}

- (void)build {
    BOOL granted = (_granted == 1);
    CGFloat permissionHeight = granted ? 0.0 : 124.0;
    CGFloat height = 472.0 + permissionHeight;
    NSRect frame = self.frame;
    CGFloat top = NSMaxY(frame);
    [self setFrame:NSMakeRect(NSMinX(frame), top - height, kWidth, height) display:NO];

    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, height)];
    CGFloat inner = kWidth - kPad * 2.0;

    // Header band with Choxie aperture mark & Settings
    CGFloat y = height - 66.0;
    NSImage *logo = [CSTheme tintedSymbol:@"camera.aperture" pointSize:19.0 weight:NSFontWeightSemibold color:[CSTheme accent]];
    NSImageView *logoView = [[NSImageView alloc] initWithFrame:NSMakeRect(kPad, y + 3.0, 22.0, 22.0)];
    logoView.image = logo;
    [content addSubview:logoView];

    NSTextField *name = [CSControls labelWithString:@"Choxieshoot" size:18.0 weight:NSFontWeightSemibold color:[CSTheme text]];
    name.frame = NSMakeRect(kPad + 28.0, y + 1.0, 180.0, 24.0);
    [content addSubview:name];

    CSButton *settingsTop = [CSButton buttonWithTitle:@"Settings" symbol:@"gearshape" kind:CSButtonKindGhost
                                               target:_target action:@selector(showPreferences:)];
    CGFloat sw = [settingsTop fittingWidth];
    settingsTop.frame = NSMakeRect(kWidth - kPad + 4.0 - sw, y, sw, 28.0);
    [content addSubview:settingsTop];

    y -= 18.0;

    if (!granted) {
        CGFloat cardH = permissionHeight - 12.0;
        y -= cardH;
        [content addSubview:[self permissionCardWithFrame:NSMakeRect(kPad, y, inner, cardH)]];
        y -= 14.0;
    }

    // Two tall Hero Capture tiles (Screenshot in Seafoam, Record video in Ember Coral)
    CGFloat tileGap = 10.0;
    CGFloat halfW = floor((inner - tileGap) / 2.0);
    CGFloat heroH = 78.0;
    y -= heroH;

    CSLauncherDeckTile *shotTile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(kPad, y, halfW, heroH)];
    shotTile.isHero = YES;
    shotTile.title = @"Screenshot";
    shotTile.subtitle = @"Select area to annotate";
    shotTile.symbolName = @"viewfinder";
    shotTile.shortcutHint = [self hintFor:CSHotKeyActionArea];
    shotTile.tileFill = [CSTheme accent];
    shotTile.tileForeground = [CSTheme onAccent];
    shotTile.target = _target;
    shotTile.action = @selector(takeScreenshot:);
    shotTile.enabled = granted;
    [content addSubview:shotTile];

    CSLauncherDeckTile *videoTile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(kPad + halfW + tileGap, y, halfW, heroH)];
    videoTile.isHero = YES;
    videoTile.title = @"Record video";
    videoTile.subtitle = @"Screen, mic & camera";
    videoTile.symbolName = @"record.circle";
    videoTile.shortcutHint = [self hintFor:CSHotKeyActionVideo];
    videoTile.tileFill = [CSTheme videoAccent];
    videoTile.tileForeground = [CSTheme onVideoAccent];
    videoTile.target = _target;
    videoTile.action = @selector(recordVideo:);
    videoTile.enabled = granted;
    [content addSubview:videoTile];

    y -= 14.0;

    // 2x2 Quick Modes Grid
    CGFloat modeH = 52.0;
    struct {
        NSString *title;
        NSString *subtitle;
        NSString *symbol;
        NSString *hint;
        SEL action;
    } modes[4] = {
        { @"Full screen", @"Capture display", @"display", [self hintFor:CSHotKeyActionFullScreen], @selector(captureFullScreen:) },
        { @"Timed shot", [NSString stringWithFormat:@"Wait %ld seconds", (long)_delay], @"timer", @"", @selector(takeDelayedScreenshot:) },
        { @"Copy text", @"Screen OCR", @"text.viewfinder", [self hintFor:CSHotKeyActionText], @selector(captureText:) },
        { @"Edit video", @"Open local file", @"film", @"", @selector(openVideo:) }
    };

    for (int row = 0; row < 2; row++) {
        y -= modeH;
        for (int col = 0; col < 2; col++) {
            int idx = row * 2 + col;
            CGFloat tx = kPad + col * (halfW + tileGap);
            CSLauncherDeckTile *tile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(tx, y, halfW, modeH)];
            tile.title = modes[idx].title;
            tile.subtitle = modes[idx].subtitle;
            tile.symbolName = modes[idx].symbol;
            tile.shortcutHint = modes[idx].hint;
            tile.tileFill = [CSTheme controlSurface];
            tile.tileBorder = [CSTheme border];
            tile.target = _target;
            tile.action = modes[idx].action;
            tile.enabled = (idx == 3) ? YES : granted;
            [content addSubview:tile];
        }
        y -= (row == 0 ? tileGap : 14.0);
    }

    // Creator row: one-click background Face Cam recorder + Creator settings
    CGFloat creatorH = 50.0;
    y -= creatorH;
    CSLauncherDeckTile *faceCamTile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(kPad, y, halfW, creatorH)];
    faceCamTile.isStudioBar = YES;
    faceCamTile.studioAccent = [CSTheme videoAccent];
    faceCamTile.title = @"Face Cam";
    faceCamTile.subtitle = @"Full-frame in background";
    faceCamTile.symbolName = @"web.camera";
    faceCamTile.target = _target;
    faceCamTile.action = @selector(recordFaceCamFullScreen:);
    [content addSubview:faceCamTile];

    CSLauncherDeckTile *creatorTile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(kPad + halfW + tileGap, y, halfW, creatorH)];
    creatorTile.title = @"Creator";
    creatorTile.subtitle = @"Camera, mic & preview";
    creatorTile.symbolName = @"slider.horizontal.3";
    creatorTile.tileFill = [CSTheme controlSurface];
    creatorTile.tileBorder = [CSTheme border];
    creatorTile.target = _target;
    creatorTile.action = @selector(openCreatorSettings:);
    [content addSubview:creatorTile];

    y -= tileGap;

    // Bottom row: Studio Library + Clipboard History side-by-side
    CGFloat studioH = 50.0;
    y -= studioH;
    CSLauncherDeckTile *studioTile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(kPad, y, halfW, studioH)];
    studioTile.isStudioBar = YES;
    studioTile.title = @"Studio Library";
    studioTile.subtitle = @"Captures & watch links";
    studioTile.symbolName = @"rectangle.stack";
    studioTile.target = _target;
    studioTile.action = @selector(openStudioLibrary:);
    [content addSubview:studioTile];

    CSLauncherDeckTile *clipTile = [[CSLauncherDeckTile alloc] initWithFrame:NSMakeRect(kPad + halfW + tileGap, y, halfW, studioH)];
    clipTile.title = @"Clipboard";
    clipTile.subtitle = @"Recent copies";
    clipTile.symbolName = @"doc.on.clipboard";
    clipTile.shortcutHint = [self hintFor:CSHotKeyActionClipboardHistory];
    clipTile.tileFill = [CSTheme controlSurface];
    clipTile.tileBorder = [CSTheme border];
    clipTile.target = _target;
    clipTile.action = @selector(toggleClipboardHistory:);
    [content addSubview:clipTile];

    // Footer divider & shortcut reminder
    NSView *line = [CSControls fillViewWithFrame:NSMakeRect(0, 42.0, kWidth, 1.0) color:[CSTheme subtleBorder]];
    [content addSubview:line];

    NSString *areaHint = [self hintFor:CSHotKeyActionArea];
    NSString *tipText = areaHint.length > 0
        ? [NSString stringWithFormat:@"Press %@ from any app to capture", areaHint]
        : @"Assign global shortcuts in Settings";
    NSTextField *tip = [CSControls labelWithString:tipText size:11.5 weight:NSFontWeightRegular color:[CSTheme mutedText]];
    tip.frame = NSMakeRect(kPad, 13.0, inner - 90.0, 16.0);
    [content addSubview:tip];

    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"3.1";
    NSTextField *ver = [CSControls labelWithString:[NSString stringWithFormat:@"v%@", version]
                                              size:11.0 weight:NSFontWeightMedium color:[CSTheme mutedText]];
    ver.alignment = NSTextAlignmentRight;
    ver.frame = NSMakeRect(kWidth - kPad - 72.0, 13.0, 72.0, 16.0);
    [content addSubview:ver];

    self.contentView = content;
}

- (NSView *)permissionCardWithFrame:(NSRect)frame {
    NSView *card = [CSControls fillViewWithFrame:frame color:[CSTheme elevatedSurface]];
    card.layer.cornerRadius = CSRadiusLarge;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [[CSTheme warning] colorWithAlphaComponent:0.55].CGColor;
    CGFloat w = NSWidth(frame), h = NSHeight(frame);

    NSTextField *title = [CSControls labelWithString:@"Allow Screen Recording to start" size:13.0 weight:NSFontWeightSemibold color:[CSTheme text]];
    title.frame = NSMakeRect(14.0, h - 30.0, w - 28.0, 18.0);
    [card addSubview:title];

    NSTextField *detail = [NSTextField wrappingLabelWithString:@"Switch Choxieshoot on in System Settings → Privacy & Security, then restart."];
    detail.font = [NSFont systemFontOfSize:11.5];
    detail.textColor = [CSTheme mutedText];
    detail.selectable = NO;
    detail.frame = NSMakeRect(14.0, 44.0, w - 28.0, 32.0);
    [card addSubview:detail];

    CSButton *allow = [CSButton buttonWithTitle:@"Open settings" symbol:nil kind:CSButtonKindPrimary target:_target action:@selector(grantPermission:)];
    CSButton *restart = [CSButton buttonWithTitle:@"Restart" symbol:nil kind:CSButtonKindPlain target:_target action:@selector(relaunch:)];
    CSButton *reset = [CSButton buttonWithTitle:@"Already on?" symbol:nil kind:CSButtonKindGhost target:_target action:@selector(resetPermission:)];
    CGFloat x = 14.0;
    for (CSButton *button in @[allow, restart, reset]) {
        button.frame = NSMakeRect(x, 10.0, [button fittingWidth], 28.0);
        x = NSMaxX(button.frame) + 6.0;
        [card addSubview:button];
    }
    _permissionCard = card;
    return card;
}

- (void)highlightPermission {
    _permissionCard.layer.borderColor = [CSTheme warning].CGColor;
    _permissionCard.layer.borderWidth = 2.0;
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 36 && _granted == 1) {
        [NSApp sendAction:@selector(takeScreenshot:) to:_target from:self];
        return;
    }
    [super keyDown:event];
}

- (void)cancelOperation:(id)sender { [self close]; }

- (void)close {
    [super close];
    if (self.onClose != nil) {
        self.onClose();
    }
}

@end
