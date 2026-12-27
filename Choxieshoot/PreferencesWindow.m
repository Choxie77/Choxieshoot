#import "PreferencesWindow.h"
#import "CSControls.h"
#import "CSMediaDevices.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import "ScreenPermission.h"
#import "ShortcutRecorderView.h"
#import <ServiceManagement/ServiceManagement.h>

static const CGFloat kWidth = 480.0;
static const CGFloat kTop = 92.0;
static const CGFloat kPad = 24.0;
static const CGFloat kRow = 40.0;

static NSInteger gLastTab = 0;

/// One line in the settings: a label, an optional explanation, and a control on the right.
@interface CSSettingRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *detail;
@property (nonatomic, strong) NSView *control;
@property (nonatomic) BOOL startsGroup;
@end

@implementation CSSettingRow
@end

@implementation PreferencesWindow {
    __weak id<PreferencesWindowDelegate> _owner;
    CSSegments *_tabs;
    NSView *_page;
    NSTextField *_shortcutMessage;
    NSMutableDictionary<NSValue *, dispatch_block_t> *_toggleActions;
}

- (instancetype)initWithDelegate:(id<PreferencesWindowDelegate>)delegate {
    self = [super initWithContentRect:NSMakeRect(0, 0, kWidth, 400.0)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _owner = delegate;
    _toggleActions = [NSMutableDictionary dictionary];
    self.title = @"Settings";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.hidesOnDeactivate = NO;
    self.floatingPanel = NO;
    self.releasedWhenClosed = NO;
    self.movableByWindowBackground = YES;
    self.backgroundColor = [CSTheme surface];
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace;

    _tabs = [[CSSegments alloc] initWithFrame:NSMakeRect(kPad, 400.0 - 74.0, kWidth - kPad * 2.0, 32.0)];
    _tabs.autoresizingMask = NSViewMinYMargin;
    _tabs.labels = @[@"General", @"Screenshots", @"Video", @"Shortcuts"];
    __weak typeof(self) weakSelf = self;
    _tabs.onSelect = ^(NSInteger index) { [weakSelf showTab:index]; };
    [self.contentView addSubview:_tabs];
    [self showTab:gLastTab];
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }

#pragma mark Row builders

- (CSSettingRow *)row:(NSString *)title detail:(nullable NSString *)detail control:(NSView *)control {
    CSSettingRow *row = [[CSSettingRow alloc] init];
    row.title = title;
    row.detail = detail;
    row.control = control;
    return row;
}

- (CSSettingRow *)row:(NSString *)title detail:(nullable NSString *)detail toggle:(NSString *)key then:(nullable dispatch_block_t)then {
    CSToggle *toggle = [CSToggle toggleWithTarget:self action:@selector(toggled:)];
    toggle.on = [CSPrefs boolForKey:key];
    [toggle setAccessibilityLabel:title];
    __weak CSToggle *weakToggle = toggle;
    _toggleActions[[NSValue valueWithNonretainedObject:toggle]] = ^{
        [CSPrefs setBool:weakToggle.on forKey:key];
        if (then != nil) {
            then();
        }
    };
    return [self row:title detail:detail control:toggle];
}

- (void)toggled:(CSToggle *)sender {
    sender.needsDisplay = YES;
    dispatch_block_t action = _toggleActions[[NSValue valueWithNonretainedObject:sender]];
    if (action != nil) {
        action();
    }
}

- (CSSettingRow *)row:(NSString *)title detail:(nullable NSString *)detail choices:(NSArray<NSString *> *)choices width:(CGFloat)width
             selected:(NSInteger)selected onSelect:(void (^)(NSInteger index))onSelect {
    CSPopUp *popUp = [[CSPopUp alloc] initWithFrame:NSMakeRect(0, 0, width, 28.0)];
    popUp.items = choices;
    popUp.selectedIndex = selected;
    popUp.onSelect = onSelect;
    [popUp setAccessibilityLabel:title];
    return [self row:title detail:detail control:popUp];
}

- (CSSettingRow *)grouped:(CSSettingRow *)row {
    row.startsGroup = YES;
    return row;
}

#pragma mark Pages

- (NSArray<CSSettingRow *> *)generalRows {
    __weak typeof(self) weakSelf = self;
    dispatch_block_t changed = ^{ [weakSelf tellOwnerSettingsChanged]; };
    NSMutableArray<CSSettingRow *> *rows = [NSMutableArray array];
    if (@available(macOS 13.0, *)) {
        CSToggle *login = [CSToggle toggleWithTarget:self action:@selector(loginToggled:)];
        login.on = SMAppService.mainAppService.status == SMAppServiceStatusEnabled;
        [login setAccessibilityLabel:@"Open at login"];
        [rows addObject:[self row:@"Open at login" detail:@"Starts quietly in the menu bar" control:login]];
    }
    [rows addObject:[self row:@"Show in the menu bar" detail:nil toggle:CSShowMenuBarIconKey then:changed]];
    [rows addObject:[self row:@"Show in the Dock" detail:@"Also shown automatically if the menu bar is full" toggle:CSShowDockIconKey then:changed]];
    [rows addObject:[self row:@"Show the start window when opened" detail:nil toggle:CSShowLauncherKey then:nil]];
    [rows addObject:[self grouped:[self row:@"Appearance" detail:nil choices:@[@"Dark", @"Match macOS", @"Light"] width:150.0
                                   selected:[CSPrefs integerForKey:CSAppearanceKey] onSelect:^(NSInteger index) {
        [CSPrefs setInteger:index forKey:CSAppearanceKey];
        [weakSelf tellOwnerAppearanceChanged];
    }]]];

    BOOL granted = [ScreenPermission isGranted];
    NSView *permission;
    if (granted) {
        NSTextField *on = [CSControls labelWithString:@"Allowed" size:12.5 weight:NSFontWeightMedium color:[CSTheme success]];
        on.alignment = NSTextAlignmentRight;
        on.frame = NSMakeRect(0, 0, 100.0, 17.0);
        permission = on;
    } else {
        permission = [CSButton buttonWithTitle:@"Allow…" symbol:nil kind:CSButtonKindPrimary target:_owner action:@selector(grantPermission:)];
        permission.frame = NSMakeRect(0, 0, 84.0, 28.0);
    }
    [rows addObject:[self grouped:[self row:@"Screen Recording access" detail:nil control:permission]]];
    if (!granted) {
        CSButton *reset = [CSButton buttonWithTitle:@"Reset…" symbol:nil kind:CSButtonKindPlain target:_owner action:@selector(resetPermission:)];
        reset.frame = NSMakeRect(0, 0, 84.0, 28.0);
        [rows addObject:[self row:@"Switched on but still not working?" detail:nil control:reset]];
    }
    return rows;
}

- (NSArray<CSSettingRow *> *)screenshotRows {
    __weak typeof(self) weakSelf = self;
    CSButton *folder = [CSButton buttonWithTitle:[CSPrefs saveFolder].lastPathComponent symbol:@"folder" kind:CSButtonKindPlain
                                          target:self action:@selector(chooseFolder:)];
    folder.frame = NSMakeRect(0, 0, MIN(200.0, [folder fittingWidth]), 28.0);
    NSArray<NSNumber *> *delays = @[@3, @5, @10];
    NSUInteger delay = [delays indexOfObject:@([CSPrefs integerForKey:CSDelaySecondsKey])];
    return @[
        [self row:@"After a capture" detail:nil
          choices:@[@"Open the editor", @"Open the editor and copy", @"Copy, no window", @"Save, no window", @"Copy and save, no window"]
            width:216.0 selected:[CSPrefs integerForKey:CSAfterCaptureKey] onSelect:^(NSInteger index) {
                [CSPrefs setInteger:index forKey:CSAfterCaptureKey];
            }],
        [self row:@"⌘C also closes the editor" detail:@"⌘V and ↩ always copy and close" toggle:CSCloseAfterCopyKey then:nil],
        [self row:@"Keep the editor above other windows" detail:nil toggle:CSKeepOnTopKey then:nil],
        [self row:@"Show a thumbnail after copying" detail:@"Click it to edit, or drag it into another app" toggle:CSShowThumbnailKey then:nil],
        [self grouped:[self row:@"Save to" detail:nil control:folder]],
        [self row:@"Ask where to save" detail:nil toggle:CSAskWhereToSaveKey then:nil],
        [self row:@"File type" detail:nil choices:@[@"PNG", @"JPEG"] width:100.0
         selected:[CSPrefs integerForKey:CSImageFormatKey] onSelect:^(NSInteger index) {
             [CSPrefs setInteger:index forKey:CSImageFormatKey];
         }],
        [self grouped:[self row:@"Delayed capture waits" detail:nil choices:@[@"3 seconds", @"5 seconds", @"10 seconds"] width:120.0
                       selected:delay == NSNotFound ? 0 : (NSInteger)delay onSelect:^(NSInteger index) {
                           [CSPrefs setInteger:delays[(NSUInteger)index].integerValue forKey:CSDelaySecondsKey];
                           (void)weakSelf;
                       }]],
        [self row:@"Play a sound" detail:nil toggle:CSPlaySoundKey then:nil]
    ];
}

- (NSArray<CSSettingRow *> *)videoRows {
    NSMutableArray<CSSettingRow *> *rows = [NSMutableArray array];
    [rows addObject:[self row:@"Face cam" detail:@"Shows a circular camera bubble over recordings" toggle:CSRecordCameraKey then:nil]];

    NSArray<CSMediaDevice *> *cameras = [CSMediaDevices videoInputDevices];
    NSMutableArray<NSString *> *camItems = [NSMutableArray arrayWithObject:@"Default Camera"];
    NSString *savedCam = [CSPrefs stringForKey:CSCameraDeviceIDKey] ?: @"";
    NSInteger camSelected = 0;
    for (NSUInteger i = 0; i < cameras.count; i++) {
        [camItems addObject:cameras[i].name];
        if (savedCam.length > 0 && [cameras[i].uniqueID isEqualToString:savedCam]) {
            camSelected = (NSInteger)i + 1;
        }
    }
    [rows addObject:[self row:@"Camera" detail:nil choices:camItems width:180.0 selected:camSelected onSelect:^(NSInteger index) {
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < cameras.count) ? cameras[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSCameraDeviceIDKey];
    }]];

    [rows addObject:[self grouped:[self row:@"Record the microphone" detail:nil toggle:CSRecordMicrophoneKey then:nil]]];

    NSArray<CSMediaDevice *> *mics = [CSMediaDevices audioInputDevices];
    NSMutableArray<NSString *> *micItems = [NSMutableArray arrayWithObject:@"System Default"];
    NSString *savedMic = [CSPrefs stringForKey:CSMicrophoneDeviceIDKey] ?: @"";
    NSInteger micSelected = 0;
    for (NSUInteger i = 0; i < mics.count; i++) {
        [micItems addObject:mics[i].name];
        if (savedMic.length > 0 && [mics[i].uniqueID isEqualToString:savedMic]) {
            micSelected = (NSInteger)i + 1;
        }
    }
    [rows addObject:[self row:@"Microphone input" detail:nil choices:micItems width:180.0 selected:micSelected onSelect:^(NSInteger index) {
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < mics.count) ? mics[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSMicrophoneDeviceIDKey];
    }]];

    if (@available(macOS 13.0, *)) {
        [rows addObject:[self row:@"Record this Mac's sound" detail:nil toggle:CSRecordSystemAudioKey then:nil]];
    }

    NSArray<CSMediaDevice *> *outputs = [CSMediaDevices audioOutputDevices];
    NSMutableArray<NSString *> *outItems = [NSMutableArray array];
    NSInteger outSelected = 0;
    if (outputs.count > 0) {
        for (NSUInteger i = 0; i < outputs.count; i++) {
            [outItems addObject:outputs[i].name];
            if (outputs[i].isDefault) {
                outSelected = (NSInteger)i;
            }
        }
    } else {
        [outItems addObject:@"System Default"];
    }
    [rows addObject:[self row:@"Audio output" detail:nil choices:outItems width:180.0 selected:outSelected onSelect:^(NSInteger index) {
        if (index >= 0 && (NSUInteger)index < outputs.count) {
            [CSMediaDevices setDefaultAudioOutputDeviceWithUID:outputs[(NSUInteger)index].uniqueID];
        }
    }]];

    [rows addObject:[self grouped:[self row:@"Show the pointer" detail:nil toggle:CSVideoRecordCursorKey then:nil]]];
    NSArray<NSNumber *> *countdowns = @[@0, @3, @5];
    NSUInteger countdown = [countdowns indexOfObject:@([CSPrefs integerForKey:CSVideoCountdownKey])];
    [rows addObject:[self row:@"Countdown" detail:nil choices:@[@"None", @"3 seconds", @"5 seconds"] width:120.0
                     selected:countdown == NSNotFound ? 0 : (NSInteger)countdown onSelect:^(NSInteger index) {
        [CSPrefs setInteger:countdowns[(NSUInteger)index].integerValue forKey:CSVideoCountdownKey];
    }]];
    [rows addObject:[self grouped:[self row:@"Frame rate" detail:nil choices:@[@"60 fps", @"30 fps"] width:100.0
                                   selected:[CSPrefs integerForKey:CSVideoFPSKey] == 30 ? 1 : 0 onSelect:^(NSInteger index) {
        [CSPrefs setInteger:index == 1 ? 30 : 60 forKey:CSVideoFPSKey];
    }]]];
    [rows addObject:[self row:@"Smaller files" detail:@"Records in HEVC. Some older devices cannot play it" toggle:CSVideoHEVCKey then:nil]];
    [rows addObject:[self row:@"Motion blur" detail:@"Uses more processor time" choices:@[@"Off", @"Light", @"Medium", @"Strong"] width:100.0
                     selected:[CSPrefs integerForKey:CSVideoMotionBlurKey] onSelect:^(NSInteger index) {
        [CSPrefs setInteger:index forKey:CSVideoMotionBlurKey];
    }]];
    return rows;
}

- (NSArray<CSSettingRow *> *)shortcutRows {
    NSMutableArray<CSSettingRow *> *rows = [NSMutableArray array];
    for (NSInteger i = 0; i < CSHotKeyActionCount; i++) {
        CSHotKeyAction action = (CSHotKeyAction)i;
        ShortcutRecorderView *recorder = [[ShortcutRecorderView alloc] initWithFrame:NSMakeRect(0, 0, 150.0, 28.0)];
        recorder.shortcut = [CSShortcut shortcutForAction:action];
        __weak typeof(self) weakSelf = self;
        __weak ShortcutRecorderView *weakRecorder = recorder;
        recorder.onShortcutChange = ^(CSShortcut *shortcut) {
            weakRecorder.shortcut = [weakSelf applyShortcut:shortcut toAction:action];
        };
        [rows addObject:[self row:[CSShortcut titleForAction:action] detail:nil control:recorder]];
    }
    return rows;
}

- (nullable CSShortcut *)applyShortcut:(nullable CSShortcut *)shortcut toAction:(CSHotKeyAction)action {
    NSString *message = @"";
    BOOL ok = [_owner preferencesSetShortcut:shortcut forAction:action error:&message];
    _shortcutMessage.stringValue = ok ? [self shortcutHelp] : message;
    _shortcutMessage.textColor = ok ? [CSTheme mutedText] : [CSTheme danger];
    return [CSShortcut shortcutForAction:action];
}

- (NSString *)shortcutHelp { return @"Click a field and press the keys. Press ⌫ to clear it. Any of these also stops a recording."; }

#pragma mark Layout

- (void)showTab:(NSInteger)index {
    gLastTab = index;
    _tabs.selectedIndex = index;
    [_toggleActions removeAllObjects];
    NSArray<CSSettingRow *> *rows = index == 0 ? [self generalRows] : (index == 1 ? [self screenshotRows] : (index == 2 ? [self videoRows] : [self shortcutRows]));

    CGFloat body = 0.0;
    for (CSSettingRow *row in rows) {
        body += (row.detail != nil ? kRow + 12.0 : kRow) + (row.startsGroup ? 17.0 : 0.0);
    }
    CGFloat footer = index == 3 ? 52.0 : 16.0;
    CGFloat height = kTop + body + footer;

    NSRect frame = self.frame;
    CGFloat top = NSMaxY(frame);
    [_page removeFromSuperview];
    [self setFrame:NSMakeRect(NSMinX(frame), top - height, kWidth, height) display:NO];
    _tabs.frame = NSMakeRect(kPad, height - 74.0, kWidth - kPad * 2.0, 32.0);

    _page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, height - kTop)];
    [self.contentView addSubview:_page];
    CGFloat y = height - kTop;
    for (CSSettingRow *row in rows) {
        if (row.startsGroup) {
            [_page addSubview:[CSControls fillViewWithFrame:NSMakeRect(kPad, y - 9.0, kWidth - kPad * 2.0, 1.0) color:[CSTheme subtleBorder]]];
            y -= 17.0;
        }
        CGFloat rowHeight = row.detail != nil ? kRow + 12.0 : kRow;
        y -= rowHeight;
        CGFloat controlWidth = NSWidth(row.control.frame), controlHeight = NSHeight(row.control.frame);
        row.control.frame = NSMakeRect(kWidth - kPad - controlWidth, y + floor((rowHeight - controlHeight) / 2.0), controlWidth, controlHeight);
        [_page addSubview:row.control];
        CGFloat labelWidth = kWidth - kPad * 2.0 - controlWidth - 12.0;
        NSTextField *title = [CSControls labelWithString:row.title size:13.0 weight:NSFontWeightRegular color:[CSTheme text]];
        title.frame = NSMakeRect(kPad, row.detail != nil ? y + 26.0 : y + 11.0, labelWidth, 18.0);
        [_page addSubview:title];
        if (row.detail != nil) {
            NSTextField *detail = [CSControls labelWithString:row.detail size:11.5 weight:NSFontWeightRegular color:[CSTheme mutedText]];
            detail.frame = NSMakeRect(kPad, y + 9.0, labelWidth, 16.0);
            [_page addSubview:detail];
        }
    }
    _shortcutMessage = nil;
    if (index == 3) {
        _shortcutMessage = [NSTextField wrappingLabelWithString:[self shortcutHelp]];
        _shortcutMessage.font = [NSFont systemFontOfSize:11.5];
        _shortcutMessage.textColor = [CSTheme mutedText];
        _shortcutMessage.selectable = NO;
        _shortcutMessage.frame = NSMakeRect(kPad, 12.0, kWidth - kPad * 2.0, 32.0);
        [_page addSubview:_shortcutMessage];
    }
}

#pragma mark Actions

- (void)tellOwnerSettingsChanged { [_owner preferencesChanged]; }
- (void)tellOwnerAppearanceChanged { [_owner preferencesAppearanceChanged]; }

- (void)loginToggled:(CSToggle *)sender {
    sender.needsDisplay = YES;
    if (@available(macOS 13.0, *)) {
        NSError *error = nil;
        SMAppService *service = SMAppService.mainAppService;
        BOOL ok = sender.on ? [service registerAndReturnError:&error] : [service unregisterAndReturnError:&error];
        if (!ok || service.status == SMAppServiceStatusRequiresApproval) {
            sender.on = service.status == SMAppServiceStatusEnabled;
            [SMAppService openSystemSettingsLoginItems];
        }
    }
}

- (void)chooseFolder:(CSButton *)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = NO;
    panel.canCreateDirectories = YES;
    panel.directoryURL = [CSPrefs saveFolder];
    panel.prompt = @"Choose";
    [panel beginSheetModalForWindow:self completionHandler:^(NSModalResponse response) {
        if (response == NSModalResponseOK && panel.URL != nil) {
            [CSPrefs setSaveFolder:panel.URL];
            [self showTab:1];
        }
    }];
}

- (void)becomeKeyWindow {
    [super becomeKeyWindow];
    // Coming back from System Settings: the access row may have changed.
    if (gLastTab == 0) {
        [ScreenPermission invalidate];
        [self showTab:0];
    }
}

- (void)cancelOperation:(id)sender { [self close]; }

- (void)close {
    [super close];
    if (self.onClose != nil) {
        self.onClose();
    }
}

@end
