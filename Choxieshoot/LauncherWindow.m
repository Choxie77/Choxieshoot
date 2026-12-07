#import "LauncherWindow.h"
#import "CSTheme.h"
#import "CSHoverTooltip.h"
#import <malloc/malloc.h>

@interface LauncherWindow () <NSWindowDelegate>

@property (nonatomic, copy) LauncherActionBlock newCaptureBlock;
@property (nonatomic, copy) LauncherActionBlock delayedBlock;
@property (nonatomic, copy) LauncherActionBlock fullScreenBlock;
@property (nonatomic, copy) LauncherActionBlock grantBlock;
@property (nonatomic, copy) LauncherActionBlock checkBlock;
@property (nonatomic, copy) LauncherActionBlock restartBlock;
@property (nonatomic, copy) LauncherActionBlock resetBlock;

@property (nonatomic, strong) NSView *permissionSection;
@property (nonatomic, strong) NSView *statusDot;
@property (nonatomic, strong) NSTextField *statusLabel;
@property (nonatomic, strong) NSTextField *detailLabel;
@property (nonatomic, strong) NSButton *grantButton;
@property (nonatomic, strong) NSButton *checkButton;
@property (nonatomic, strong) NSButton *delayedButton;
@property (nonatomic) BOOL granted;

@end

@implementation LauncherWindow

- (instancetype)initWithNewCapture:(LauncherActionBlock)newCapture
                     delayedCapture:(LauncherActionBlock)delayed
                        fullScreen:(LauncherActionBlock)fullScreen
                   grantPermission:(LauncherActionBlock)grant
                     checkPermission:(LauncherActionBlock)check
                        restartBlock:(LauncherActionBlock)restart
                          resetBlock:(LauncherActionBlock)reset {
    NSRect contentRect = NSMakeRect(0, 0, 480, 368);
    self = [super initWithContentRect:contentRect
                            styleMask:(NSWindowStyleMaskTitled |
                                       NSWindowStyleMaskClosable |
                                       NSWindowStyleMaskMiniaturizable |
                                       NSWindowStyleMaskFullSizeContentView |
                                       NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self == nil) {
        return nil;
    }

    self.title = @"Choxieshoot";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.floatingPanel = NO;
    self.becomesKeyOnlyIfNeeded = NO;
    self.worksWhenModal = YES;
    self.hidesOnDeactivate = NO;
    self.level = NSNormalWindowLevel;
    self.movableByWindowBackground = YES;
    self.releasedWhenClosed = NO;
    self.opaque = YES;
    self.backgroundColor = [CSTheme surface];
    self.acceptsMouseMovedEvents = YES;
    self.collectionBehavior = NSWindowCollectionBehaviorDefault;
    self.delegate = self;
    [self enableTrafficLightMinimizeButton];

    _newCaptureBlock = [newCapture copy];
    _delayedBlock = [delayed copy];
    _fullScreenBlock = [fullScreen copy];
    _grantBlock = [grant copy];
    _checkBlock = [check copy];
    _restartBlock = [restart copy];
    _resetBlock = [reset copy];

    NSView *root = [[NSView alloc] initWithFrame:contentRect];
    root.wantsLayer = YES;
    root.layer.backgroundColor = [CSTheme surface].CGColor;
    self.contentView = root;

    [self buildContentInView:root];
    [self updateScreenRecordingGranted:NO];
    return self;
}

- (NSTextField *)labelWithString:(NSString *)string
                            font:(NSFont *)font
                           color:(NSColor *)color
                           frame:(NSRect)frame {
    NSTextField *label = [NSTextField labelWithString:string];
    label.font = font;
    label.textColor = color;
    label.frame = frame;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

- (NSButton *)actionButtonWithTitle:(NSString *)title symbol:(nullable NSString *)symbolName frame:(NSRect)frame action:(SEL)action {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.bezelStyle = NSBezelStyleRounded;
    button.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    if (symbolName != nil) {
        NSImage *img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:title];
        if (img != nil) {
            button.image = img;
            button.imagePosition = NSImageLeading;
        }
    }
    button.frame = frame;
    return button;
}

- (NSView *)makeHairlineAtY:(CGFloat)y width:(CGFloat)width color:(NSColor *)color {
    NSView *line = [[NSView alloc] initWithFrame:NSMakeRect(24.0, y, width, 1.0)];
    line.wantsLayer = YES;
    line.layer.backgroundColor = color.CGColor;
    return line;
}

- (void)addShortcutRowWithKey:(NSString *)keycap
                        label:(NSString *)text
                       origin:(NSPoint)origin
                       inView:(NSView *)parent {
    NSTextField *keyLbl = [NSTextField labelWithString:keycap];
    keyLbl.font = [NSFont monospacedSystemFontOfSize:10.5 weight:NSFontWeightMedium];
    keyLbl.textColor = [CSTheme text];
    keyLbl.alignment = NSTextAlignmentCenter;
    keyLbl.wantsLayer = YES;
    keyLbl.layer.backgroundColor = [CSTheme pillSurface].CGColor;
    keyLbl.layer.cornerRadius = CSRadiusSmall;
    keyLbl.layer.borderWidth = 1.0;
    keyLbl.layer.borderColor = [CSTheme subtleBorder].CGColor;
    keyLbl.frame = NSMakeRect(origin.x, origin.y, 48.0, 18.0);
    [parent addSubview:keyLbl];

    NSTextField *desc = [self labelWithString:text
                                         font:[NSFont systemFontOfSize:11.0 weight:NSFontWeightRegular]
                                        color:[CSTheme mutedText]
                                        frame:NSMakeRect(origin.x + 56.0, origin.y + 1.0, 152.0, 16.0)];
    [parent addSubview:desc];
}

- (void)buildContentInView:(NSView *)content {
    // Header block (below traffic lights, crisp 4pt/8pt grid)
    NSView *heroBadge = [[NSView alloc] initWithFrame:NSMakeRect(24, 286, 38, 38)];
    heroBadge.wantsLayer = YES;
    heroBadge.layer.backgroundColor = [CSTheme pillSurface].CGColor;
    heroBadge.layer.cornerRadius = CSRadiusMedium;
    heroBadge.layer.borderWidth = 1.0;
    heroBadge.layer.borderColor = [CSTheme border].CGColor;

    NSImageView *heroIcon = [[NSImageView alloc] initWithFrame:NSMakeRect(8, 8, 22, 22)];
    NSImage *camImg = [NSImage imageWithSystemSymbolName:@"camera.viewfinder" accessibilityDescription:@"Choxieshoot"];
    if (camImg != nil) {
        heroIcon.image = camImg;
        heroIcon.contentTintColor = [CSTheme accent];
    }
    [heroBadge addSubview:heroIcon];
    [content addSubview:heroBadge];

    NSTextField *heading = [self labelWithString:@""
                                            font:[NSFont systemFontOfSize:19 weight:NSFontWeightBold]
                                           color:[CSTheme text]
                                           frame:NSMakeRect(74, 304, 382, 24)];
    heading.attributedStringValue = [[NSAttributedString alloc] initWithString:@"Choxieshoot" attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:19 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [CSTheme text],
        NSKernAttributeName: @(-0.35)
    }];
    [content addSubview:heading];

    NSTextField *subtitle = [self labelWithString:@"Local screenshots and screen recordings for macOS."
                                             font:[NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
                                            color:[CSTheme mutedText]
                                            frame:NSMakeRect(74, 285, 382, 17)];
    [content addSubview:subtitle];

    // Primary capture row (only Screenshot carries accent fill)
    NSButton *newButton = [self actionButtonWithTitle:@"Screenshot"
                                               symbol:@"viewfinder"
                                                frame:NSMakeRect(24, 232, 152, 34)
                                               action:@selector(newCaptureClicked:)];
    newButton.font = [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold];
    newButton.bezelColor = [CSTheme accent];
    newButton.keyEquivalent = @"\r";
    [content addSubview:newButton];

    NSButton *videoButton = [self actionButtonWithTitle:@"Record video"
                                                 symbol:@"video.fill"
                                                  frame:NSMakeRect(184, 232, 136, 34)
                                                 action:@selector(recordVideoClicked:)];
    [content addSubview:videoButton];

    NSButton *editVideoButton = [self actionButtonWithTitle:@"Edit video…"
                                                     symbol:@"film"
                                                      frame:NSMakeRect(328, 232, 128, 34)
                                                     action:@selector(openVideoClicked:)];
    [content addSubview:editVideoButton];

    // Secondary capture row
    self.delayedButton = [self actionButtonWithTitle:@"3s delay"
                                              symbol:@"timer"
                                               frame:NSMakeRect(24, 196, 212, 28)
                                              action:@selector(delayedClicked:)];
    [content addSubview:self.delayedButton];

    NSButton *fullButton = [self actionButtonWithTitle:@"Full screen"
                                                symbol:@"macwindow"
                                                 frame:NSMakeRect(244, 196, 212, 28)
                                                action:@selector(fullScreenClicked:)];
    [content addSubview:fullButton];

    [content addSubview:[self makeHairlineAtY:178 width:432 color:[CSTheme border]]];

    // Screen Recording permission status (flat layout grouped by space + hairline)
    self.permissionSection = [[NSView alloc] initWithFrame:NSMakeRect(20, 82, 440, 88)];
    self.permissionSection.wantsLayer = YES;
    self.permissionSection.layer.cornerRadius = CSRadiusMedium;
    [content addSubview:self.permissionSection];

    self.statusDot = [[NSView alloc] initWithFrame:NSMakeRect(4, 65, 8, 8)];
    self.statusDot.wantsLayer = YES;
    self.statusDot.layer.cornerRadius = 4.0;
    [self.permissionSection addSubview:self.statusDot];

    self.statusLabel = [self labelWithString:@"Checking Screen Recording access"
                                        font:[NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold]
                                       color:[CSTheme text]
                                       frame:NSMakeRect(18, 60, 290, 18)];
    [self.permissionSection addSubview:self.statusLabel];

    self.detailLabel = [self labelWithString:@""
                                        font:[NSFont systemFontOfSize:11 weight:NSFontWeightRegular]
                                       color:[CSTheme mutedText]
                                       frame:NSMakeRect(4, 14, 304, 40)];
    self.detailLabel.lineBreakMode = NSLineBreakByWordWrapping;
    self.detailLabel.maximumNumberOfLines = 2;
    [self.permissionSection addSubview:self.detailLabel];

    self.grantButton = [self actionButtonWithTitle:@"Grant Access"
                                            symbol:nil
                                             frame:NSMakeRect(316, 56, 120, 26)
                                            action:@selector(grantClicked:)];
    self.grantButton.controlSize = NSControlSizeSmall;
    self.grantButton.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    [self.permissionSection addSubview:self.grantButton];

    self.checkButton = [self actionButtonWithTitle:@"Check again"
                                            symbol:nil
                                             frame:NSMakeRect(316, 28, 120, 22)
                                            action:@selector(checkClicked:)];
    self.checkButton.controlSize = NSControlSizeSmall;
    self.checkButton.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
    [self.permissionSection addSubview:self.checkButton];

    NSButton *restartButton = [self actionButtonWithTitle:@"Restart"
                                                   symbol:nil
                                                    frame:NSMakeRect(316, 2, 58, 22)
                                                   action:@selector(restartClicked:)];
    restartButton.controlSize = NSControlSizeSmall;
    restartButton.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular];
    [self.permissionSection addSubview:restartButton];

    NSButton *resetButton = [self actionButtonWithTitle:@"Reset"
                                                 symbol:nil
                                                  frame:NSMakeRect(378, 2, 58, 22)
                                                 action:@selector(resetClicked:)];
    resetButton.controlSize = NSControlSizeSmall;
    resetButton.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular];
    [self.permissionSection addSubview:resetButton];

    [content addSubview:[self makeHairlineAtY:72 width:432 color:[CSTheme subtleBorder]]];

    // Compact 2x2 shortcut reference footer (no middle dots)
    [self addShortcutRowWithKey:@"⌘⇧2" label:@"Capture or stop video" origin:NSMakePoint(24, 42) inView:content];
    [self addShortcutRowWithKey:@"Tab" label:@"Switch Photo / Video" origin:NSMakePoint(24, 18) inView:content];
    [self addShortcutRowWithKey:@"⇧⌘C" label:@"Copy text & QR (OCR)" origin:NSMakePoint(248, 42) inView:content];
    [self addShortcutRowWithKey:@"⌘O" label:@"Open video to edit" origin:NSMakePoint(248, 18) inView:content];

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:newButton
                 title:@"Area Screenshot"
              shortcut:@"⌘⇧2"
           explanation:@"Freeze the screen (including open menus) and drag any region to annotate, copy, or OCR."];
    [tips registerView:videoButton
                 title:@"Record Screen Video"
              shortcut:@"Tab"
           explanation:@"Select an area to record crisp 60 fps MP4 video, then cut moments and crop in Video Studio."];
    [tips registerView:editVideoButton
                 title:@"Open Video Studio"
              shortcut:@"⌘O"
           explanation:@"Open an existing MP4 or MOV file from disk to trim, cut interior segments, crop, or export GIF."];
    [tips registerView:self.delayedButton
                 title:@"Delayed Capture"
              shortcut:nil
           explanation:@"Count down before freezing the screen so you have time to open menus or hover states."];
    [tips registerView:fullButton
                 title:@"Capture Full Screen"
              shortcut:@"F"
           explanation:@"Immediately capture the entire active display into the annotation editor."];
    [tips registerView:self.grantButton
                 title:@"Screen Recording Settings"
              shortcut:nil
           explanation:@"Open macOS Privacy & Security → Screen Recording to grant or review capture permission."];
    [tips registerView:self.checkButton
                 title:@"Check Permission"
              shortcut:nil
           explanation:@"Verify whether macOS has granted Screen Recording access to this running process."];
    [tips registerView:restartButton
                 title:@"Restart Choxieshoot"
              shortcut:nil
           explanation:@"Relaunch the app so macOS applies newly toggled Screen Recording permissions."];
    [tips registerView:resetButton
                 title:@"Reset TCC Entry"
              shortcut:nil
           explanation:@"Clear cached macOS Screen Recording entries from older builds and request fresh permission."];
}

- (void)setDelaySeconds:(NSInteger)seconds {
    self.delayedButton.title = [NSString stringWithFormat:@"%lds delay", (long)seconds];
}

- (void)updateScreenRecordingGranted:(BOOL)granted {
    self.granted = granted;
    self.statusDot.layer.backgroundColor = (granted ? [CSTheme success] : [CSTheme danger]).CGColor;
    self.statusLabel.stringValue = granted ? @"Screen Recording granted" : @"Screen Recording required";
    self.detailLabel.stringValue = granted
        ? @"Ready to capture screenshots and video. Everything stays local on your Mac."
        : @"Enable Choxieshoot in System Settings → Privacy & Security → Screen Recording, then restart.";
    self.grantButton.title = granted ? @"Open settings" : @"Grant access";
}

- (void)focusPermissions {
    self.permissionSection.layer.borderWidth = 1.5;
    self.permissionSection.layer.borderColor = [CSTheme accent].CGColor;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        self.permissionSection.layer.borderWidth = 0.0;
        self.permissionSection.layer.borderColor = nil;
    });
}

- (void)newCaptureClicked:(id)sender {
    if (self.newCaptureBlock != nil) {
        self.newCaptureBlock();
    }
}

- (void)recordVideoClicked:(id)sender {
    if (self.recordVideoBlock != nil) {
        self.recordVideoBlock();
    }
}

- (void)openVideoClicked:(id)sender {
    if (self.openVideoBlock != nil) {
        self.openVideoBlock();
    }
}

- (void)delayedClicked:(id)sender {
    if (self.delayedBlock != nil) {
        self.delayedBlock();
    }
}

- (void)fullScreenClicked:(id)sender {
    if (self.fullScreenBlock != nil) {
        self.fullScreenBlock();
    }
}

- (void)grantClicked:(id)sender {
    if (self.grantBlock != nil) {
        self.grantBlock();
    }
}

- (void)checkClicked:(id)sender {
    if (self.checkBlock != nil) {
        self.checkBlock();
    }
}

- (void)restartClicked:(id)sender {
    if (self.restartBlock != nil) {
        self.restartBlock();
    }
}

- (void)resetClicked:(id)sender {
    if (self.resetBlock != nil) {
        self.resetBlock();
    }
}

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

- (void)enableTrafficLightMinimizeButton {
    NSButton *miniBtn = [self standardWindowButton:NSWindowMiniaturizeButton];
    if (miniBtn != nil) {
        miniBtn.enabled = YES;
        miniBtn.target = self;
        miniBtn.action = @selector(minimizeLauncherClicked:);
    }
}

- (void)makeKeyAndOrderFront:(id)sender {
    [super makeKeyAndOrderFront:sender];
    [self enableTrafficLightMinimizeButton];
}

- (void)orderFrontRegardless {
    [super orderFrontRegardless];
    [self enableTrafficLightMinimizeButton];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [self enableTrafficLightMinimizeButton];
}

- (void)minimizeLauncherClicked:(id)sender {
    self.collectionBehavior = NSWindowCollectionBehaviorDefault;
    [super miniaturize:sender];
}

- (void)performMiniaturize:(id)sender {
    [self minimizeLauncherClicked:sender];
}

- (void)closeLauncherClicked:(id)sender {
    [self close];
}

- (void)close {
    [self orderOut:nil];
    self.newCaptureBlock = nil;
    self.delayedBlock = nil;
    self.fullScreenBlock = nil;
    self.grantBlock = nil;
    self.checkBlock = nil;
    self.restartBlock = nil;
    self.resetBlock = nil;
    self.recordVideoBlock = nil;
    self.openVideoBlock = nil;
    NSButton *miniBtn = [self standardWindowButton:NSWindowMiniaturizeButton];
    miniBtn.target = nil;
    self.contentView = [[NSView alloc] initWithFrame:NSZeroRect];
    LauncherActionBlock closeBlock = self.onClose;
    self.onClose = nil;
    [super close];
    if (closeBlock != nil) {
        closeBlock();
    }
    malloc_zone_pressure_relief(NULL, 0);
}

- (void)windowWillClose:(NSNotification *)notification {
    LauncherActionBlock closeBlock = self.onClose;
    self.onClose = nil;
    if (closeBlock != nil) {
        closeBlock();
    }
}

- (void)cancelOperation:(id)sender {
    [self closeLauncherClicked:sender];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown) {
        if (event.keyCode == 53) { // Escape
            [self closeLauncherClicked:nil];
            return YES;
        }
        if (event.modifierFlags & NSEventModifierFlagCommand) {
            NSString *key = [[event.charactersIgnoringModifiers lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([key isEqualToString:@"w"]) {
                [self closeLauncherClicked:nil];
                return YES;
            }
            if ([key isEqualToString:@"m"]) {
                [self minimizeLauncherClicked:nil];
                return YES;
            }
        }
    }
    return [super performKeyEquivalent:event];
}

@end
