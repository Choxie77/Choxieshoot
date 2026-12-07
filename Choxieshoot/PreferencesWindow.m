#import "PreferencesWindow.h"
#import "ShortcutRecorderView.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import <Carbon/Carbon.h>
#import <malloc/malloc.h>

NSString *const CSShowLauncherKey = @"CSShowLauncher";
NSString *const CSShowMenuBarIconKey = @"CSShowMenuBarIcon";
NSString *const CSPlaySoundKey = @"CSPlaySound";
NSString *const CSDelaySecondsKey = @"CSDelaySeconds";
NSString *const CSRecordMicrophoneKey = @"CSRecordMicrophone";
NSString *const CSVideoFPSKey = @"CSVideoFPS";
NSString *const CSVideoMotionBlurKey = @"CSVideoMotionBlur";
NSString *const CSVideoRecordCursorKey = @"CSVideoRecordCursor";
NSString *const CSVideoCursorMotionBlurKey = @"CSVideoCursorMotionBlur";

@interface PreferencesWindow () <NSWindowDelegate>

@property (nonatomic, weak) id<PreferencesWindowDelegate> preferencesDelegate;
@property (nonatomic, strong) NSSegmentedControl *tabSegment;
@property (nonatomic, strong) NSArray<NSView *> *tabPages;

@property (nonatomic, strong) NSButton *showLauncherCheckbox;
@property (nonatomic, strong) NSButton *showMenuBarCheckbox;
@property (nonatomic, strong) NSButton *playSoundCheckbox;
@property (nonatomic, strong) NSPopUpButton *delayPopup;

@property (nonatomic, strong) NSPopUpButton *videoFPSPopup;
@property (nonatomic, strong) NSPopUpButton *videoMotionBlurPopup;
@property (nonatomic, strong) NSButton *videoRecordCursorCheckbox;
@property (nonatomic, strong) NSButton *videoCursorBlurCheckbox;
@property (nonatomic, strong) NSButton *videoMicDefaultCheckbox;

@property (nonatomic, strong) ShortcutRecorderView *recorder;
@property (nonatomic, strong) NSTextField *shortcutErrorLabel;

@property (nonatomic, strong) NSView *permissionDot;
@property (nonatomic, strong) NSTextField *permissionStatusLabel;
@property (nonatomic, strong) NSTextField *permissionDetailLabel;

@end

@implementation PreferencesWindow

- (instancetype)initWithDelegate:(id<PreferencesWindowDelegate>)delegate {
    NSRect contentRect = NSMakeRect(0, 0, 500, 412);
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
    self.title = @"Preferences";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.floatingPanel = NO;
    self.becomesKeyOnlyIfNeeded = NO;
    self.worksWhenModal = YES;
    self.hidesOnDeactivate = NO;
    self.level = NSNormalWindowLevel;
    self.releasedWhenClosed = NO;
    self.opaque = YES;
    self.movableByWindowBackground = YES;
    self.collectionBehavior = NSWindowCollectionBehaviorDefault;
    self.preferencesDelegate = delegate;
    self.delegate = self;
    self.backgroundColor = [CSTheme surface];
    [self enableTrafficLightMinimizeButton];

    NSView *content = [[NSView alloc] initWithFrame:contentRect];
    content.wantsLayer = YES;
    content.layer.backgroundColor = [CSTheme surface].CGColor;
    self.contentView = content;

    // Header strip with clean segmented navigation (replaces retro bordered NSTabView)
    NSView *header = [[NSView alloc] initWithFrame:NSMakeRect(0, contentRect.size.height - 52.0, contentRect.size.width, 52.0)];
    header.wantsLayer = YES;
    header.layer.backgroundColor = [CSTheme controlSurface].CGColor;
    [content addSubview:header];

    self.tabSegment = [NSSegmentedControl segmentedControlWithLabels:@[@"General", @"Video", @"Shortcuts", @"Permissions"]
                                                        trackingMode:NSSegmentSwitchTrackingSelectOne
                                                              target:self
                                                              action:@selector(tabSegmentChanged:)];
    self.tabSegment.segmentStyle = NSSegmentStyleTexturedRounded;
    self.tabSegment.controlSize = NSControlSizeRegular;
    self.tabSegment.selectedSegment = 0;
    self.tabSegment.frame = NSMakeRect(86.0, 12.0, 328.0, 28.0);
    [header addSubview:self.tabSegment];

    NSView *divider = [[NSView alloc] initWithFrame:NSMakeRect(0, contentRect.size.height - 53.0, contentRect.size.width, 1.0)];
    divider.wantsLayer = YES;
    divider.layer.backgroundColor = [CSTheme border].CGColor;
    [content addSubview:divider];

    self.tabPages = @[
        [self buildGeneralView],
        [self buildVideoView],
        [self buildShortcutsView],
        [self buildPermissionsView]
    ];
    for (NSUInteger i = 0; i < self.tabPages.count; i++) {
        NSView *page = self.tabPages[i];
        page.hidden = (i != 0);
        [content addSubview:page];
    }

    [self refreshFromSettings];
    return self;
}

- (void)tabSegmentChanged:(NSSegmentedControl *)sender {
    NSInteger idx = sender.selectedSegment;
    for (NSInteger i = 0; i < (NSInteger)self.tabPages.count; i++) {
        self.tabPages[(NSUInteger)i].hidden = (i != idx);
    }
}

- (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:key] == nil) {
        return defaultValue;
    }
    return [defaults boolForKey:key];
}

- (NSTextField *)labelWithString:(NSString *)string
                            font:(NSFont *)font
                           color:(NSColor *)color
                           frame:(NSRect)frame {
    NSTextField *label = [NSTextField labelWithString:string];
    label.font = font;
    label.textColor = color;
    label.frame = frame;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.maximumNumberOfLines = 3;
    return label;
}

- (NSButton *)checkboxWithTitle:(NSString *)title frame:(NSRect)frame action:(SEL)action {
    NSButton *checkbox = [NSButton checkboxWithTitle:title target:self action:action];
    checkbox.font = [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
    checkbox.frame = frame;
    return checkbox;
}

- (NSView *)buildGeneralView {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 356)];
    NSTextField *title = [self labelWithString:@"General"
                                          font:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]
                                         color:[CSTheme text]
                                         frame:NSMakeRect(24, 308, 300, 22)];
    [view addSubview:title];

    self.showLauncherCheckbox = [self checkboxWithTitle:@"Show launcher window at launch"
                                                  frame:NSMakeRect(24, 264, 420, 22)
                                                 action:@selector(generalCheckboxChanged:)];
    [view addSubview:self.showLauncherCheckbox];

    self.showMenuBarCheckbox = [self checkboxWithTitle:@"Show menu bar icon"
                                                 frame:NSMakeRect(24, 232, 420, 22)
                                                action:@selector(generalCheckboxChanged:)];
    [view addSubview:self.showMenuBarCheckbox];

    self.playSoundCheckbox = [self checkboxWithTitle:@"Play capture sound"
                                               frame:NSMakeRect(24, 200, 420, 22)
                                              action:@selector(generalCheckboxChanged:)];
    [view addSubview:self.playSoundCheckbox];

    NSTextField *delayLabel = [self labelWithString:@"Delayed capture"
                                               font:[NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
                                              color:[CSTheme text]
                                              frame:NSMakeRect(24, 152, 140, 20)];
    [view addSubview:delayLabel];

    self.delayPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(172, 146, 136, 28) pullsDown:NO];
    [self.delayPopup addItemsWithTitles:@[@"3 seconds", @"5 seconds", @"10 seconds"]];
    self.delayPopup.target = self;
    self.delayPopup.action = @selector(delayChanged:);
    [view addSubview:self.delayPopup];

    NSTextField *hint = [self labelWithString:@"You can hide both the launcher and menu bar icon and run from the Dock."
                                         font:[NSFont systemFontOfSize:11 weight:NSFontWeightRegular]
                                        color:[CSTheme mutedText]
                                        frame:NSMakeRect(24, 88, 452, 34)];
    [view addSubview:hint];
    return view;
}

- (NSView *)buildVideoView {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 356)];
    NSTextField *title = [self labelWithString:@"Video recording"
                                          font:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]
                                         color:[CSTheme text]
                                         frame:NSMakeRect(24, 308, 300, 22)];
    [view addSubview:title];

    NSTextField *fpsLabel = [self labelWithString:@"Frame rate"
                                             font:[NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
                                            color:[CSTheme text]
                                            frame:NSMakeRect(24, 264, 130, 20)];
    [view addSubview:fpsLabel];

    self.videoFPSPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(164, 258, 220, 28) pullsDown:NO];
    [self.videoFPSPopup addItemsWithTitles:@[@"60 fps", @"30 fps"]];
    self.videoFPSPopup.target = self;
    self.videoFPSPopup.action = @selector(videoSettingsChanged:);
    [view addSubview:self.videoFPSPopup];

    NSTextField *blurLabel = [self labelWithString:@"Motion blur"
                                              font:[NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
                                             color:[CSTheme text]
                                             frame:NSMakeRect(24, 224, 130, 20)];
    [view addSubview:blurLabel];

    self.videoMotionBlurPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(164, 218, 220, 28) pullsDown:NO];
    [self.videoMotionBlurPopup addItemsWithTitles:@[
        @"Off (Default)",
        @"Subtle",
        @"Medium",
        @"Strong"
    ]];
    self.videoMotionBlurPopup.target = self;
    self.videoMotionBlurPopup.action = @selector(videoSettingsChanged:);
    [view addSubview:self.videoMotionBlurPopup];

    self.videoRecordCursorCheckbox = [self checkboxWithTitle:@"Record mouse cursor in videos"
                                                       frame:NSMakeRect(24, 176, 400, 22)
                                                      action:@selector(videoSettingsChanged:)];
    [view addSubview:self.videoRecordCursorCheckbox];

    self.videoCursorBlurCheckbox = [self checkboxWithTitle:@"Apply smooth motion blur to cursor"
                                                     frame:NSMakeRect(44, 146, 380, 22)
                                                    action:@selector(videoSettingsChanged:)];
    [view addSubview:self.videoCursorBlurCheckbox];

    self.videoMicDefaultCheckbox = [self checkboxWithTitle:@"Enable microphone audio by default"
                                                     frame:NSMakeRect(24, 112, 400, 22)
                                                    action:@selector(videoSettingsChanged:)];
    [view addSubview:self.videoMicDefaultCheckbox];

    NSTextField *hint = [self labelWithString:@"Motion blur smooths fast pointer movement while keeping scrolled pages readable."
                                         font:[NSFont systemFontOfSize:11 weight:NSFontWeightRegular]
                                        color:[CSTheme mutedText]
                                        frame:NSMakeRect(24, 56, 452, 34)];
    [view addSubview:hint];
    return view;
}

- (NSView *)buildShortcutsView {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 356)];
    NSTextField *title = [self labelWithString:@"Global shortcut"
                                          font:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]
                                         color:[CSTheme text]
                                         frame:NSMakeRect(24, 308, 300, 22)];
    [view addSubview:title];

    NSTextField *subtitle = [self labelWithString:@"Click the field, then press the key combination you want."
                                             font:[NSFont systemFontOfSize:11.5 weight:NSFontWeightRegular]
                                            color:[CSTheme mutedText]
                                            frame:NSMakeRect(24, 282, 440, 18)];
    [view addSubview:subtitle];

    self.recorder = [[ShortcutRecorderView alloc] initWithFrame:NSMakeRect(24, 232, 236, 36)];
    __weak typeof(self) weakSelf = self;
    self.recorder.onShortcutChange = ^(CSShortcut *shortcut) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf applyShortcut:shortcut];
    };
    [view addSubview:self.recorder];

    NSButton *resetButton = [NSButton buttonWithTitle:@"Reset default" target:self action:@selector(resetShortcut:)];
    resetButton.bezelStyle = NSBezelStyleRounded;
    resetButton.frame = NSMakeRect(272, 236, 152, 28);
    [view addSubview:resetButton];

    NSTextField *recommended = [self labelWithString:@"Presets"
                                                font:[NSFont systemFontOfSize:11.5 weight:NSFontWeightSemibold]
                                               color:[CSTheme mutedText]
                                               frame:NSMakeRect(24, 196, 200, 18)];
    [view addSubview:recommended];

    NSArray<NSArray *> *presets = @[
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_2 modifiers:(cmdKey | shiftKey)], @"Default"],
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_S modifiers:(controlKey | optionKey)], @"Quiet"],
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_X modifiers:(optionKey | cmdKey)], @"Option-Cmd-X"],
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_2 modifiers:(controlKey | cmdKey)], @"Control-Cmd-2"]
    ];
    CGFloat x = 24;
    for (NSArray *preset in presets) {
        CSShortcut *shortcut = preset[0];
        NSButton *button = [NSButton buttonWithTitle:[shortcut displayString] target:self action:@selector(presetClicked:)];
        button.bezelStyle = NSBezelStyleRounded;
        button.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium];
        button.frame = NSMakeRect(x, 160, 106, 28);
        button.tag = [presets indexOfObject:preset];
        [view addSubview:button];
        x += 114;
    }

    self.shortcutErrorLabel = [self labelWithString:@""
                                               font:[NSFont systemFontOfSize:11 weight:NSFontWeightMedium]
                                              color:[CSTheme danger]
                                              frame:NSMakeRect(24, 124, 452, 18)];
    [view addSubview:self.shortcutErrorLabel];

    NSTextField *note = [self labelWithString:@"Avoid ⌘⇧3, ⌘⇧4, and ⌘⇧5 used by macOS screenshots. Use at least one modifier key (⌘, ⌥, or ⌃) or a function key."
                                          font:[NSFont systemFontOfSize:11 weight:NSFontWeightRegular]
                                         color:[CSTheme mutedText]
                                         frame:NSMakeRect(24, 68, 452, 40)];
    [view addSubview:note];
    return view;
}

- (NSView *)buildPermissionsView {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 356)];
    NSTextField *title = [self labelWithString:@"Screen Recording"
                                          font:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]
                                         color:[CSTheme text]
                                         frame:NSMakeRect(24, 308, 300, 22)];
    [view addSubview:title];

    self.permissionDot = [[NSView alloc] initWithFrame:NSMakeRect(24, 271, 8, 8)];
    self.permissionDot.wantsLayer = YES;
    self.permissionDot.layer.cornerRadius = 4.0;
    [view addSubview:self.permissionDot];

    self.permissionStatusLabel = [self labelWithString:@"Checking"
                                                  font:[NSFont systemFontOfSize:13 weight:NSFontWeightSemibold]
                                                 color:[CSTheme text]
                                                 frame:NSMakeRect(40, 265, 380, 20)];
    [view addSubview:self.permissionStatusLabel];

    self.permissionDetailLabel = [self labelWithString:@""
                                                  font:[NSFont systemFontOfSize:11.5 weight:NSFontWeightRegular]
                                                 color:[CSTheme mutedText]
                                                 frame:NSMakeRect(24, 208, 452, 48)];
    [view addSubview:self.permissionDetailLabel];

    NSArray *titles = @[@"Open settings", @"Check again", @"Restart app", @"Reset access"];
    NSArray *selectors = @[NSStringFromSelector(@selector(grantClicked:)),
                           NSStringFromSelector(@selector(checkClicked:)),
                           NSStringFromSelector(@selector(restartClicked:)),
                           NSStringFromSelector(@selector(resetClicked:))];
    CGFloat y = 152;
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        NSButton *button = [NSButton buttonWithTitle:titles[(NSUInteger)i] target:self action:NSSelectorFromString(selectors[(NSUInteger)i])];
        button.bezelStyle = NSBezelStyleRounded;
        button.frame = NSMakeRect(24 + (i % 2) * 204, y - (i / 2) * 38, 188, 28);
        [view addSubview:button];
    }

    NSTextField *note = [self labelWithString:@"macOS applies Screen Recording access after a relaunch. If captures show only the desktop while the toggle is on, reset access and grant again."
                                          font:[NSFont systemFontOfSize:11 weight:NSFontWeightRegular]
                                         color:[CSTheme mutedText]
                                         frame:NSMakeRect(24, 48, 452, 48)];
    [view addSubview:note];
    return view;
}

- (void)refreshFromSettings {
    self.showLauncherCheckbox.state = [self boolForKey:CSShowLauncherKey defaultValue:YES] ? NSControlStateValueOn : NSControlStateValueOff;
    self.showMenuBarCheckbox.state = [self boolForKey:CSShowMenuBarIconKey defaultValue:YES] ? NSControlStateValueOn : NSControlStateValueOff;
    self.playSoundCheckbox.state = [self boolForKey:CSPlaySoundKey defaultValue:NO] ? NSControlStateValueOn : NSControlStateValueOff;

    NSInteger delay = [[NSUserDefaults standardUserDefaults] integerForKey:CSDelaySecondsKey];
    if (delay <= 0) {
        delay = 3;
    }
    NSInteger index = delay == 5 ? 1 : (delay == 10 ? 2 : 0);
    [self.delayPopup selectItemAtIndex:index];

    // Video settings
    NSInteger fps = [[NSUserDefaults standardUserDefaults] integerForKey:CSVideoFPSKey];
    [self.videoFPSPopup selectItemAtIndex:(fps == 30 ? 1 : 0)];

    NSInteger blur = [[NSUserDefaults standardUserDefaults] objectForKey:CSVideoMotionBlurKey]
        ? [[NSUserDefaults standardUserDefaults] integerForKey:CSVideoMotionBlurKey]
        : 0; // Default to Off (0)
    if (blur < 0 || blur > 3) {
        blur = 0;
    }
    [self.videoMotionBlurPopup selectItemAtIndex:blur];

    BOOL recCursor = [self boolForKey:CSVideoRecordCursorKey defaultValue:YES];
    self.videoRecordCursorCheckbox.state = recCursor ? NSControlStateValueOn : NSControlStateValueOff;

    BOOL cursorBlur = [self boolForKey:CSVideoCursorMotionBlurKey defaultValue:YES];
    self.videoCursorBlurCheckbox.state = cursorBlur ? NSControlStateValueOn : NSControlStateValueOff;
    self.videoCursorBlurCheckbox.enabled = recCursor;

    BOOL micDef = [self boolForKey:CSRecordMicrophoneKey defaultValue:NO];
    self.videoMicDefaultCheckbox.state = micDef ? NSControlStateValueOn : NSControlStateValueOff;

    self.recorder.shortcut = [self.preferencesDelegate preferencesCurrentShortcut];
    [self refreshPermissions];
}

- (void)refreshPermissions {
    BOOL granted = [self.preferencesDelegate preferencesScreenRecordingGranted];
    self.permissionDot.layer.backgroundColor = (granted ? [CSTheme success] : [CSTheme danger]).CGColor;
    self.permissionStatusLabel.stringValue = granted ? @"Screen Recording granted" : @"Screen Recording required";
    self.permissionDetailLabel.stringValue = granted
        ? @"Captures include other apps. You can revoke this at any time in System Settings."
        : @"Enable Choxieshoot in System Settings → Privacy & Security → Screen Recording. If it is already on for an older build, use Reset access.";
}

- (void)enableTrafficLightMinimizeButton {
    NSButton *miniBtn = [self standardWindowButton:NSWindowMiniaturizeButton];
    if (miniBtn != nil) {
        miniBtn.enabled = YES;
        miniBtn.target = self;
        miniBtn.action = @selector(minimizePreferencesClicked:);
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

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

- (void)minimizePreferencesClicked:(id)sender {
    self.collectionBehavior = NSWindowCollectionBehaviorDefault;
    [super miniaturize:sender];
}

- (void)performMiniaturize:(id)sender {
    [self minimizePreferencesClicked:sender];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [self enableTrafficLightMinimizeButton];
    [self refreshFromSettings];
}

#pragma mark - General

- (void)generalCheckboxChanged:(id)sender {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:self.showLauncherCheckbox.state == NSControlStateValueOn forKey:CSShowLauncherKey];
    [defaults setBool:self.showMenuBarCheckbox.state == NSControlStateValueOn forKey:CSShowMenuBarIconKey];
    [defaults setBool:self.playSoundCheckbox.state == NSControlStateValueOn forKey:CSPlaySoundKey];
    [self.preferencesDelegate preferencesGeneralSettingsChanged];
}

- (void)delayChanged:(NSPopUpButton *)sender {
    NSArray *values = @[@3, @5, @10];
    NSInteger seconds = [values[sender.indexOfSelectedItem] integerValue];
    [[NSUserDefaults standardUserDefaults] setInteger:seconds forKey:CSDelaySecondsKey];
    [self.preferencesDelegate preferencesGeneralSettingsChanged];
}

#pragma mark - Video

- (void)videoSettingsChanged:(id)sender {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSInteger fps = (self.videoFPSPopup.indexOfSelectedItem == 1) ? 30 : 60;
    [defaults setInteger:fps forKey:CSVideoFPSKey];

    NSInteger blurMode = self.videoMotionBlurPopup.indexOfSelectedItem;
    [defaults setInteger:blurMode forKey:CSVideoMotionBlurKey];

    BOOL recCursor = (self.videoRecordCursorCheckbox.state == NSControlStateValueOn);
    [defaults setBool:recCursor forKey:CSVideoRecordCursorKey];
    self.videoCursorBlurCheckbox.enabled = recCursor;

    BOOL cursorBlur = (self.videoCursorBlurCheckbox.state == NSControlStateValueOn);
    [defaults setBool:cursorBlur forKey:CSVideoCursorMotionBlurKey];

    BOOL micDef = (self.videoMicDefaultCheckbox.state == NSControlStateValueOn);
    [defaults setBool:micDef forKey:CSRecordMicrophoneKey];
}

#pragma mark - Shortcuts

- (void)applyShortcut:(CSShortcut *)shortcut {
    NSString *error = nil;
    BOOL applied = [self.preferencesDelegate preferencesApplyShortcut:shortcut errorMessage:&error];
    if (applied) {
        self.shortcutErrorLabel.stringValue = @"";
    } else {
        self.shortcutErrorLabel.stringValue = error ?: @"That shortcut could not be registered.";
        self.recorder.shortcut = [self.preferencesDelegate preferencesCurrentShortcut];
    }
}

- (void)resetShortcut:(id)sender {
    CSShortcut *defaultShortcut = [CSShortcut defaultShortcut];
    self.recorder.shortcut = defaultShortcut;
    [self applyShortcut:defaultShortcut];
}

- (void)presetClicked:(NSButton *)sender {
    NSArray<NSArray *> *presets = @[
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_2 modifiers:(cmdKey | shiftKey)], @"Default"],
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_S modifiers:(controlKey | optionKey)], @"Quiet"],
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_X modifiers:(optionKey | cmdKey)], @"Option-Cmd-X"],
        @[[CSShortcut shortcutWithKeyCode:kVK_ANSI_2 modifiers:(controlKey | cmdKey)], @"Control-Cmd-2"]
    ];
    if (sender.tag < 0 || sender.tag >= (NSInteger)presets.count) {
        return;
    }
    CSShortcut *shortcut = presets[sender.tag][0];
    self.recorder.shortcut = shortcut;
    [self applyShortcut:shortcut];
}

#pragma mark - Permissions

- (void)grantClicked:(id)sender {
    [self.preferencesDelegate preferencesGrantScreenRecording];
    [self refreshPermissions];
}

- (void)checkClicked:(id)sender {
    [self.preferencesDelegate preferencesCheckScreenRecording];
    [self refreshPermissions];
}

- (void)restartClicked:(id)sender {
    [self.preferencesDelegate preferencesRestartApplication];
}

- (void)resetClicked:(id)sender {
    [self.preferencesDelegate preferencesResetScreenRecording];
}

- (void)cancelOperation:(id)sender {
    [self close];
}

- (void)close {
    [self orderOut:nil];
    self.recorder.onShortcutChange = nil;
    NSButton *miniBtn = [self standardWindowButton:NSWindowMiniaturizeButton];
    miniBtn.target = nil;
    self.contentView = [[NSView alloc] initWithFrame:NSZeroRect];
    void (^closeBlock)(void) = self.onClose;
    self.onClose = nil;
    [super close];
    if (closeBlock != nil) {
        closeBlock();
    }
    malloc_zone_pressure_relief(NULL, 0);
}

- (void)windowWillClose:(NSNotification *)notification {
    void (^closeBlock)(void) = self.onClose;
    self.onClose = nil;
    if (closeBlock != nil) {
        closeBlock();
    }
}

@end
