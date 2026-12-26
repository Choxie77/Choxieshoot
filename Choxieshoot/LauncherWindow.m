#import "LauncherWindow.h"
#import "AppDelegate.h"
#import "CSControls.h"
#import "CSShortcut.h"
#import "CSTheme.h"

static const CGFloat kWidth = 380.0;
static const CGFloat kPad = 20.0;

@implementation LauncherWindow {
    __weak id _target;
    NSInteger _delay;
    NSInteger _granted;  // -1 until known
    NSView *_permissionCard;
}

- (instancetype)initWithTarget:(id)target delaySeconds:(NSInteger)delaySeconds {
    self = [super initWithContentRect:NSMakeRect(0, 0, kWidth, 300.0)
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

- (NSString *)hintFor:(CSHotKeyAction)action { return [[CSShortcut shortcutForAction:action] displayString] ?: @""; }

- (CSButton *)row:(NSString *)title symbol:(NSString *)symbol hint:(NSString *)hint action:(SEL)action frame:(NSRect)frame {
    CSButton *button = [CSButton buttonWithTitle:title symbol:symbol kind:CSButtonKindGhost target:_target action:action];
    button.alignsLeft = YES;
    button.hint = hint;
    button.symbolSize = 13.0;
    button.font = [NSFont systemFontOfSize:13.0 weight:NSFontWeightRegular];
    button.frame = frame;
    return button;
}

- (void)setPermissionGranted:(BOOL)granted {
    if (_granted == (NSInteger)granted) {
        return;
    }
    _granted = granted;
    [self build];
}

- (void)build {
    CGFloat permissionHeight = _granted ? 0.0 : 128.0;
    CGFloat height = 338.0 + permissionHeight;
    NSRect frame = self.frame;
    CGFloat top = NSMaxY(frame);
    [self setFrame:NSMakeRect(NSMinX(frame), top - height, kWidth, height) display:NO];
    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, height)];
    CGFloat inner = kWidth - kPad * 2.0;
    CGFloat y = height - 74.0;

    NSTextField *name = [CSControls labelWithString:@"Choxieshoot" size:20.0 weight:NSFontWeightSemibold color:[CSTheme text]];
    name.frame = NSMakeRect(kPad, y, inner, 26.0);
    [content addSubview:name];
    y -= 16.0;

    if (!_granted) {
        y -= permissionHeight - 12.0;
        [content addSubview:[self permissionCardWithFrame:NSMakeRect(kPad, y, inner, permissionHeight - 12.0)]];
        y -= 14.0;
    }

    // The two things people come here for
    CGFloat half = floor((inner - 8.0) / 2.0);
    y -= 44.0;
    CSButton *shot = [CSButton buttonWithTitle:@"Screenshot" symbol:@"viewfinder" kind:CSButtonKindPrimary
                                        target:_target action:@selector(takeScreenshot:)];
    CSButton *video = [CSButton buttonWithTitle:@"Record video" symbol:@"record.circle" kind:CSButtonKindPrimary
                                         target:_target action:@selector(recordVideo:)];
    video.accentColor = [CSTheme videoAccent];
    video.onAccentColor = [CSTheme onVideoAccent];
    shot.frame = NSMakeRect(kPad, y, half, 44.0);
    video.frame = NSMakeRect(kPad + half + 8.0, y, half, 44.0);
    for (CSButton *button in @[shot, video]) {
        button.font = [NSFont systemFontOfSize:13.5 weight:NSFontWeightSemibold];
        button.symbolSize = 15.0;
        button.enabled = _granted;
        [content addSubview:button];
    }
    y -= 14.0;

    NSArray<CSButton *> *rows = @[
        [self row:@"Full screen" symbol:@"display" hint:[self hintFor:CSHotKeyActionFullScreen] action:@selector(captureFullScreen:) frame:NSZeroRect],
        [self row:[NSString stringWithFormat:@"In %ld seconds", (long)_delay] symbol:@"timer" hint:@"" action:@selector(takeDelayedScreenshot:) frame:NSZeroRect],
        [self row:@"Copy text from the screen" symbol:@"text.viewfinder" hint:[self hintFor:CSHotKeyActionText] action:@selector(captureText:) frame:NSZeroRect],
        [self row:@"Edit a video" symbol:@"film" hint:@"" action:@selector(openVideo:) frame:NSZeroRect]
    ];
    for (CSButton *row in rows) {
        y -= 32.0;
        row.frame = NSMakeRect(kPad - 4.0, y, inner + 8.0, 32.0);
        [content addSubview:row];
    }

    NSView *line = [CSControls fillViewWithFrame:NSMakeRect(0, 48.0, kWidth, 1.0) color:[CSTheme subtleBorder]];
    [content addSubview:line];
    NSString *area = [self hintFor:CSHotKeyActionArea];
    NSTextField *tip = [CSControls labelWithString:area.length > 0 ? [NSString stringWithFormat:@"Press %@ from any app", area] : @"Set a shortcut in Settings"
                                              size:12.0 weight:NSFontWeightRegular color:[CSTheme mutedText]];
    tip.frame = NSMakeRect(kPad, 16.0, 220.0, 16.0);
    [content addSubview:tip];
    CSButton *settings = [CSButton buttonWithTitle:@"Settings" symbol:@"gearshape" kind:CSButtonKindGhost
                                            target:_target action:@selector(showPreferences:)];
    CGFloat width = [settings fittingWidth];
    settings.frame = NSMakeRect(kWidth - kPad + 8.0 - width, 10.0, width, 28.0);
    [content addSubview:settings];

    self.contentView = content;
}

- (NSView *)permissionCardWithFrame:(NSRect)frame {
    NSView *card = [CSControls fillViewWithFrame:frame color:[CSTheme elevatedSurface]];
    card.layer.cornerRadius = CSRadiusLarge;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [CSTheme border].CGColor;
    CGFloat w = NSWidth(frame), h = NSHeight(frame);
    NSTextField *title = [CSControls labelWithString:@"Allow Screen Recording to start" size:13.0 weight:NSFontWeightSemibold color:[CSTheme text]];
    title.frame = NSMakeRect(14.0, h - 32.0, w - 28.0, 18.0);
    [card addSubview:title];
    NSTextField *detail = [NSTextField wrappingLabelWithString:@"macOS asks for this before any app can see the screen. Switch Choxieshoot on, then restart it."];
    detail.font = [NSFont systemFontOfSize:12.0];
    detail.textColor = [CSTheme mutedText];
    detail.selectable = NO;
    detail.frame = NSMakeRect(14.0, 48.0, w - 28.0, 34.0);
    [card addSubview:detail];

    CSButton *allow = [CSButton buttonWithTitle:@"Open settings" symbol:nil kind:CSButtonKindPrimary target:_target action:@selector(grantPermission:)];
    CSButton *restart = [CSButton buttonWithTitle:@"Restart" symbol:nil kind:CSButtonKindPlain target:_target action:@selector(relaunch:)];
    CSButton *reset = [CSButton buttonWithTitle:@"It is already on" symbol:nil kind:CSButtonKindGhost target:_target action:@selector(resetPermission:)];
    CGFloat x = 14.0;
    for (CSButton *button in @[allow, restart, reset]) {
        button.frame = NSMakeRect(x, 11.0, [button fittingWidth], 28.0);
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
