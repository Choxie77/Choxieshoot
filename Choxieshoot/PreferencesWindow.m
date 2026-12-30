#import "PreferencesWindow.h"
#import "CSClipboardHistory.h"
#import "CSControls.h"
#import "CSMediaDevices.h"
#import "CSStudioServer.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import "ScreenPermission.h"
#import "ShortcutRecorderView.h"
#import <ServiceManagement/ServiceManagement.h>

static const CGFloat kWidth = 524.0;
static const CGFloat kTop = 86.0;
static const CGFloat kPad = 20.0;
static const CGFloat kCardPad = 14.0;
static const CGFloat kRow = 40.0;
static const CGFloat kControlRailW = 192.0;

static NSInteger gLastTab = 0;

/// One line in the settings: a label, an optional explanation, and a control on the right.
@interface CSSettingRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *detail;
@property (nonatomic, strong) NSView *control;
@property (nonatomic) BOOL startsGroup;
@property (nonatomic, copy, nullable) NSString *sectionHeader;
@end

@implementation CSSettingRow
@end

@implementation PreferencesWindow {
    __weak id<PreferencesWindowDelegate> _owner;
    CSSegments *_tabs;
    NSView *_page;
    NSTextField *_shortcutMessage;
    NSSlider *_qualitySlider;
    NSTextField *_qualityLabel;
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
    _tabs.labels = @[@"General", @"Screenshots", @"Video", @"Creator", @"Library", @"Shortcuts"];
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

- (CSSettingRow *)grouped:(CSSettingRow *)row header:(NSString *)header {
    row.startsGroup = YES;
    row.sectionHeader = header;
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
        [rows addObject:[self grouped:[self row:@"Open at login" detail:@"Starts quietly in the menu bar" control:login] header:@"Startup & Dock"]];
        [rows addObject:[self row:@"Show in the menu bar" detail:nil toggle:CSShowMenuBarIconKey then:changed]];
    } else {
        [rows addObject:[self grouped:[self row:@"Show in the menu bar" detail:nil toggle:CSShowMenuBarIconKey then:changed] header:@"Startup & Dock"]];
    }
    [rows addObject:[self row:@"Show in the Dock" detail:@"Also shown automatically if the menu bar is full" toggle:CSShowDockIconKey then:changed]];
    [rows addObject:[self row:@"Show launcher when opened" detail:nil toggle:CSShowLauncherKey then:nil]];
    [rows addObject:[self grouped:[self row:@"Appearance" detail:nil choices:@[@"Dark", @"Match macOS", @"Light"] width:kControlRailW
                                   selected:[CSPrefs integerForKey:CSAppearanceKey] onSelect:^(NSInteger index) {
        [CSPrefs setInteger:index forKey:CSAppearanceKey];
        [weakSelf tellOwnerAppearanceChanged];
    }] header:@"Appearance"]];

    BOOL granted = [ScreenPermission isGranted];
    NSView *permission;
    if (granted) {
        NSTextField *on = [CSControls labelWithString:@"Allowed" size:12.5 weight:NSFontWeightSemibold color:[CSTheme success]];
        on.alignment = NSTextAlignmentRight;
        on.frame = NSMakeRect(0, 0, 100.0, 17.0);
        permission = on;
    } else {
        permission = [CSButton buttonWithTitle:@"Allow…" symbol:nil kind:CSButtonKindPrimary target:_owner action:@selector(grantPermission:)];
        permission.frame = NSMakeRect(0, 0, 88.0, 28.0);
    }
    [rows addObject:[self grouped:[self row:@"Screen Recording access" detail:nil control:permission] header:@"Permissions"]];
    if (!granted) {
        CSButton *reset = [CSButton buttonWithTitle:@"Reset…" symbol:nil kind:CSButtonKindPlain target:_owner action:@selector(resetPermission:)];
        reset.frame = NSMakeRect(0, 0, 88.0, 28.0);
        [rows addObject:[self row:@"Switched on but still not working?" detail:nil control:reset]];
    }
    return rows;
}

- (void)qualitySliderChanged:(NSSlider *)sender {
    NSInteger q = MIN(MAX(lround(sender.doubleValue), 50), 100);
    sender.integerValue = q;
    [CSPrefs setInteger:q forKey:CSImageQualityKey];
    _qualityLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)q];
}

- (NSArray<CSSettingRow *> *)screenshotRows {
    __weak typeof(self) weakSelf = self;
    CSButton *folder = [CSButton buttonWithTitle:[CSPrefs saveFolder].lastPathComponent symbol:@"folder" kind:CSButtonKindPlain
                                          target:self action:@selector(chooseFolder:)];
    folder.frame = NSMakeRect(0, 0, kControlRailW, 28.0);
    NSArray<NSNumber *> *delays = @[@3, @5, @10];
    NSUInteger delay = [delays indexOfObject:@([CSPrefs integerForKey:CSDelaySecondsKey])];

    NSArray<NSNumber *> *formats = @[@(CSImageFormatJPEG), @(CSImageFormatPNG), @(CSImageFormatHEIC)];
    NSInteger currentFormat = [CSPrefs integerForKey:CSImageFormatKey];
    NSUInteger fmtIdx = [formats indexOfObject:@(currentFormat)];
    BOOL isLossless = (currentFormat == CSImageFormatPNG);

    NSView *qualityWrap = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kControlRailW, 28.0)];
    _qualitySlider = [[NSSlider alloc] initWithFrame:NSMakeRect(0, 5.0, kControlRailW - 58.0, 18.0)];
    _qualitySlider.controlSize = NSControlSizeSmall;
    _qualitySlider.minValue = 50.0;
    _qualitySlider.maxValue = 100.0;
    NSInteger qVal = MIN(MAX([CSPrefs integerForKey:CSImageQualityKey], 50), 100);
    _qualitySlider.doubleValue = (double)qVal;
    _qualitySlider.trackFillColor = [CSTheme accent];
    _qualitySlider.target = self;
    _qualitySlider.action = @selector(qualitySliderChanged:);
    _qualitySlider.enabled = !isLossless;
    [_qualitySlider setAccessibilityLabel:@"Compression quality"];
    [qualityWrap addSubview:_qualitySlider];

    _qualityLabel = [CSControls labelWithString:(isLossless ? @"Lossless" : [NSString stringWithFormat:@"%ld%%", (long)qVal])
                                           size:11.5 weight:NSFontWeightMedium color:[CSTheme mutedText]];
    _qualityLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.5 weight:NSFontWeightMedium];
    _qualityLabel.alignment = NSTextAlignmentRight;
    _qualityLabel.frame = NSMakeRect(kControlRailW - 54.0, 6.0, 54.0, 16.0);
    [qualityWrap addSubview:_qualityLabel];

    NSInteger scaleMode = MIN(MAX([CSPrefs integerForKey:CSImageScaleModeKey], 0), 3);

    return @[
        [self grouped:[self row:@"After capture" detail:nil
                        choices:@[@"Open editor", @"Open editor and copy", @"Copy, no window", @"Save, no window", @"Copy and save, no window"]
                          width:kControlRailW selected:[CSPrefs integerForKey:CSAfterCaptureKey] onSelect:^(NSInteger index) {
                              [CSPrefs setInteger:index forKey:CSAfterCaptureKey];
                          }] header:@"Capture behavior"],
        [self row:@"⌘C also closes editor" detail:@"⌘V and ↩ always copy and close" toggle:CSCloseAfterCopyKey then:nil],
        [self row:@"Keep editor above windows" detail:nil toggle:CSKeepOnTopKey then:nil],
        [self row:@"Show thumbnail after copying" detail:@"Click to edit, or drag into another app" toggle:CSShowThumbnailKey then:nil],
        [self grouped:[self row:@"Save to" detail:nil control:folder] header:@"Saving & Optimization"],
        [self row:@"Ask where to save" detail:nil toggle:CSAskWhereToSaveKey then:nil],
        [self row:@"File format" detail:nil choices:@[@"JPEG (Smaller)", @"PNG (Lossless)", @"HEIC (Apple)"] width:kControlRailW
         selected:fmtIdx == NSNotFound ? 0 : (NSInteger)fmtIdx onSelect:^(NSInteger index) {
             NSInteger chosen = formats[(NSUInteger)index].integerValue;
             [CSPrefs setInteger:chosen forKey:CSImageFormatKey];
             BOOL lossless = (chosen == CSImageFormatPNG);
             __strong typeof(weakSelf) strongSelf = weakSelf;
             if (strongSelf != nil) {
                 strongSelf->_qualitySlider.enabled = !lossless;
                 strongSelf->_qualityLabel.stringValue = lossless ? @"Lossless" : [NSString stringWithFormat:@"%ld%%", (long)MIN(MAX([CSPrefs integerForKey:CSImageQualityKey], 50), 100)];
             }
         }],
        [self row:@"Compression quality" detail:@"85% balances sharpness and file size" control:qualityWrap],
        [self row:@"Resolution" detail:nil choices:@[@"Full (Retina)", @"1× Standard", @"Max 1920 px", @"Max 1280 px"] width:kControlRailW
         selected:scaleMode onSelect:^(NSInteger index) {
             [CSPrefs setInteger:index forKey:CSImageScaleModeKey];
         }],
        [self row:@"Optimize for sharing" detail:@"Converts to sRGB and trims metadata for smaller files" toggle:CSImageOptimizeKey then:nil],
        [self grouped:[self row:@"Delayed capture waits" detail:nil choices:@[@"3 seconds", @"5 seconds", @"10 seconds"] width:kControlRailW
                       selected:delay == NSNotFound ? 0 : (NSInteger)delay onSelect:^(NSInteger index) {
                           [CSPrefs setInteger:delays[(NSUInteger)index].integerValue forKey:CSDelaySecondsKey];
                       }] header:@"Timing & feedback"],
        [self row:@"Play capture sound" detail:nil toggle:CSPlaySoundKey then:nil]
    ];
}

- (NSArray<CSSettingRow *> *)videoRows {
    NSMutableArray<CSSettingRow *> *rows = [NSMutableArray array];
    NSColor *coral = [CSTheme videoAccent];
    CSSettingRow *faceCamRow = [self grouped:[self row:@"Face cam" detail:@"Shows a circular camera bubble over recordings" toggle:CSRecordCameraKey then:nil] header:@"Face Cam"];
    ((CSToggle *)faceCamRow.control).accentColor = coral;
    [rows addObject:faceCamRow];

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
    [rows addObject:[self row:@"Camera" detail:nil choices:camItems width:kControlRailW selected:camSelected onSelect:^(NSInteger index) {
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < cameras.count) ? cameras[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSCameraDeviceIDKey];
    }]];

    CSSettingRow *micRow = [self grouped:[self row:@"Microphone" detail:nil toggle:CSRecordMicrophoneKey then:nil] header:@"Audio"];
    ((CSToggle *)micRow.control).accentColor = coral;
    [rows addObject:micRow];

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
    [rows addObject:[self row:@"Input device" detail:nil choices:micItems width:kControlRailW selected:micSelected onSelect:^(NSInteger index) {
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < mics.count) ? mics[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSMicrophoneDeviceIDKey];
    }]];

    if (@available(macOS 13.0, *)) {
        CSSettingRow *sysRow = [self row:@"Mac sound" detail:nil toggle:CSRecordSystemAudioKey then:nil];
        ((CSToggle *)sysRow.control).accentColor = coral;
        [rows addObject:sysRow];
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
    [rows addObject:[self row:@"Audio output" detail:nil choices:outItems width:kControlRailW selected:outSelected onSelect:^(NSInteger index) {
        if (index >= 0 && (NSUInteger)index < outputs.count) {
            [CSMediaDevices setDefaultAudioOutputDeviceWithUID:outputs[(NSUInteger)index].uniqueID];
        }
    }]];

    CSSettingRow *cursorRow = [self grouped:[self row:@"Show cursor" detail:nil toggle:CSVideoRecordCursorKey then:nil] header:@"Recording"];
    ((CSToggle *)cursorRow.control).accentColor = coral;
    [rows addObject:cursorRow];
    NSArray<NSNumber *> *countdowns = @[@0, @3, @5];
    NSUInteger countdown = [countdowns indexOfObject:@([CSPrefs integerForKey:CSVideoCountdownKey])];
    [rows addObject:[self row:@"Countdown" detail:nil choices:@[@"None", @"3 seconds", @"5 seconds"] width:kControlRailW
                     selected:countdown == NSNotFound ? 0 : (NSInteger)countdown onSelect:^(NSInteger index) {
        [CSPrefs setInteger:countdowns[(NSUInteger)index].integerValue forKey:CSVideoCountdownKey];
    }]];
    [rows addObject:[self grouped:[self row:@"Frame rate" detail:nil choices:@[@"60 fps", @"30 fps"] width:kControlRailW
                                   selected:[CSPrefs integerForKey:CSVideoFPSKey] == 30 ? 1 : 0 onSelect:^(NSInteger index) {
        [CSPrefs setInteger:index == 1 ? 30 : 60 forKey:CSVideoFPSKey];
    }] header:@"Quality"]];
    CSSettingRow *hevcRow = [self row:@"Smaller files" detail:@"Records in HEVC. Some older devices cannot play it" toggle:CSVideoHEVCKey then:nil];
    ((CSToggle *)hevcRow.control).accentColor = coral;
    [rows addObject:hevcRow];
    [rows addObject:[self row:@"Motion blur" detail:@"Uses more processor time" choices:@[@"Off", @"Light", @"Medium", @"Strong"] width:kControlRailW
                     selected:[CSPrefs integerForKey:CSVideoMotionBlurKey] onSelect:^(NSInteger index) {
        [CSPrefs setInteger:index forKey:CSVideoMotionBlurKey];
    }]];
    return rows;
}

- (NSString *)formatBytes:(unsigned long long)bytes {
    if (bytes < 1024ULL) return [NSString stringWithFormat:@"%llu B", bytes];
    if (bytes < 1024ULL * 1024ULL) return [NSString stringWithFormat:@"%.0f KB", (double)bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1f MB", (double)bytes / (1024.0 * 1024.0)];
}

- (NSView *)storageControlWithText:(NSString *)text buttonTitle:(NSString *)btnTitle action:(SEL)action enabled:(BOOL)enabled {
    NSView *wrap = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kControlRailW, 28.0)];
    CSButton *btn = [CSButton buttonWithTitle:btnTitle symbol:nil kind:CSButtonKindPlain target:self action:action];
    CGFloat bw = MAX(64.0, [btn fittingWidth]);
    btn.frame = NSMakeRect(kControlRailW - bw, 0, bw, 28.0);
    btn.enabled = enabled;
    [wrap addSubview:btn];

    NSTextField *info = [CSControls labelWithString:text size:11.5 weight:NSFontWeightRegular color:[CSTheme mutedText]];
    info.font = [NSFont monospacedDigitSystemFontOfSize:11.5 weight:NSFontWeightRegular];
    info.alignment = NSTextAlignmentRight;
    info.frame = NSMakeRect(0, 6.0, kControlRailW - bw - 8.0, 16.0);
    [wrap addSubview:info];
    return wrap;
}

- (void)toggleFullFrameFaceCamClicked:(id)sender {
    if ([_owner respondsToSelector:@selector(preferencesToggleFullFrameFaceCam)]) {
        [_owner preferencesToggleFullFrameFaceCam];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gLastTab == 3) {
                [self showTab:3];
            }
        });
    }
}

- (NSArray<CSSettingRow *> *)creatorRows {
    NSMutableArray<CSSettingRow *> *rows = [NSMutableArray array];
    NSColor *coral = [CSTheme videoAccent];
    BOOL isRecording = [_owner respondsToSelector:@selector(preferencesIsFullFrameFaceCamRecording)]
        && [_owner preferencesIsFullFrameFaceCamRecording];

    CSButton *recordBtn = [CSButton buttonWithTitle:(isRecording ? @"Stop" : @"Record")
                                             symbol:(isRecording ? @"stop.fill" : @"record.circle")
                                               kind:CSButtonKindPrimary
                                             target:self
                                             action:@selector(toggleFullFrameFaceCamClicked:)];
    recordBtn.accentColor = coral;
    recordBtn.onAccentColor = [CSTheme onVideoAccent];
    recordBtn.frame = NSMakeRect(0, 0, MAX(104.0, [recordBtn fittingWidth]), 28.0);
    [rows addObject:[self grouped:[self row:@"Full-frame face cam"
                                     detail:@"Records camera in the background while you keep working"
                                    control:recordBtn]
                           header:@"Face Cam Recorder"]];

    NSInteger savedRes = MIN(MAX([CSPrefs integerForKey:CSCreatorFaceCamResolutionKey], 0), 2);
    [rows addObject:[self row:@"Resolution"
                       detail:@"Higher resolution uses slightly more CPU and disk space"
                      choices:@[@"720p (Lightest)", @"1080p (Balanced)", @"Best available"]
                        width:kControlRailW
                     selected:savedRes
                     onSelect:^(NSInteger index) {
                         [CSPrefs setInteger:index forKey:CSCreatorFaceCamResolutionKey];
                     }]];

    CSSettingRow *micRow = [self row:@"Record microphone"
                              detail:@"Capture your voice directly into the face cam file"
                              toggle:CSCreatorFaceCamMicKey
                                then:nil];
    ((CSToggle *)micRow.control).accentColor = coral;
    [rows addObject:micRow];

    CSSettingRow *previewRow = [self row:@"Show floating preview"
                                  detail:@"Off hides the window for pure background recording"
                                  toggle:CSCreatorFaceCamPreviewKey
                                    then:nil];
    ((CSToggle *)previewRow.control).accentColor = coral;
    [rows addObject:previewRow];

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
    [rows addObject:[self grouped:[self row:@"Camera" detail:nil choices:camItems width:kControlRailW selected:camSelected onSelect:^(NSInteger index) {
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < cameras.count) ? cameras[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSCameraDeviceIDKey];
    }] header:@"Camera & Audio"]];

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
    [rows addObject:[self row:@"Input device" detail:nil choices:micItems width:kControlRailW selected:micSelected onSelect:^(NSInteger index) {
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < mics.count) ? mics[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSMicrophoneDeviceIDKey];
    }]];

    CSSettingRow *mirrorRow = [self row:@"Mirror preview" detail:@"Only flips the live preview, not the saved video" toggle:CSFaceCamMirroredKey then:nil];
    ((CSToggle *)mirrorRow.control).accentColor = coral;
    [rows addObject:mirrorRow];

    NSArray<NSNumber *> *countdowns = @[@0, @3, @5];
    NSUInteger countdown = [countdowns indexOfObject:@([CSPrefs integerForKey:CSVideoCountdownKey])];
    [rows addObject:[self grouped:[self row:@"Countdown" detail:nil choices:@[@"None", @"3 seconds", @"5 seconds"] width:kControlRailW
                                   selected:countdown == NSNotFound ? 0 : (NSInteger)countdown onSelect:^(NSInteger index) {
        [CSPrefs setInteger:countdowns[(NSUInteger)index].integerValue forKey:CSVideoCountdownKey];
    }] header:@"Output"]];
    CSSettingRow *hevcRow = [self row:@"Smaller files (HEVC)" detail:@"Uses hardware encoding when available" toggle:CSVideoHEVCKey then:nil];
    ((CSToggle *)hevcRow.control).accentColor = coral;
    [rows addObject:hevcRow];
    return rows;
}

- (void)cleanLibraryClicked:(id)sender {
    [[CSStudioServer sharedServer] cleanUnpinnedLibrarySessions];
    [self showTab:4];
}

- (void)clearClipboardClicked:(id)sender {
    [[CSClipboardHistory sharedHistory] clearAll];
    if ([_owner respondsToSelector:@selector(preferencesClipboardSettingsChanged)]) {
        [_owner preferencesClipboardSettingsChanged];
    }
    [self showTab:4];
}

- (NSArray<CSSettingRow *> *)libraryRows {
    __weak typeof(self) weakSelf = self;
    NSArray<NSNumber *> *libDays = @[@7, @30, @90, @0];
    NSUInteger libIdx = [libDays indexOfObject:@([CSPrefs integerForKey:CSLibraryRetentionDaysKey])];
    unsigned long long libBytes = 0;
    NSUInteger libCount = [[CSStudioServer sharedServer] librarySessionCountAndTotalBytes:&libBytes];
    NSView *libStorage = [self storageControlWithText:[self formatBytes:libBytes]
                                          buttonTitle:@"Clean"
                                               action:@selector(cleanLibraryClicked:)
                                              enabled:libCount > 0];

    NSArray<NSNumber *> *clipMins = @[@15, @60, @360, @1440, @4320, @10080, @(-1)];
    NSUInteger clipMinIdx = [clipMins indexOfObject:@([CSPrefs integerForKey:CSClipboardRetentionMinutesKey])];

    NSArray<NSNumber *> *clipMax = @[@15, @25, @50, @100];
    NSUInteger clipMaxIdx = [clipMax indexOfObject:@([CSPrefs integerForKey:CSClipboardMaxItemsKey])];

    NSArray<CSClipboardItem *> *clipItems = [[CSClipboardHistory sharedHistory] items];
    unsigned long long clipBytes = [[CSClipboardHistory sharedHistory] totalDiskBytes];
    NSString *clipSummary = [NSString stringWithFormat:@"%lu · %@", (unsigned long)clipItems.count, [self formatBytes:clipBytes]];
    NSView *clipStorage = [self storageControlWithText:clipSummary
                                           buttonTitle:@"Clear"
                                                action:@selector(clearClipboardClicked:)
                                               enabled:clipItems.count > 0];

    dispatch_block_t clipChanged = ^{
        [weakSelf.owner preferencesClipboardSettingsChanged];
    };

    return @[
        [self grouped:[self row:@"Auto-delete unsaved"
                         detail:@"Saved (⌘L) and pinned items are always kept"
                        choices:@[@"After 7 days", @"After 30 days", @"After 90 days", @"Never"]
                          width:kControlRailW
                       selected:libIdx == NSNotFound ? 1 : (NSInteger)libIdx
                       onSelect:^(NSInteger index) {
                           [CSPrefs setInteger:libDays[(NSUInteger)index].integerValue forKey:CSLibraryRetentionDaysKey];
                           [[CSStudioServer sharedServer] cleanExpiredLibrarySessions];
                           [weakSelf showTab:4];
                       }] header:@"Media Library"],
        [self row:@"Library storage" detail:@"Removes unsaved items now" control:libStorage],

        [self grouped:[self row:@"Save clipboard history"
                         detail:@"Lightweight, disk-backed, skips passwords"
                         toggle:CSClipboardEnabledKey
                           then:clipChanged] header:@"Clipboard History"],
        [self row:@"Keep items for" detail:nil
          choices:@[@"15 minutes", @"1 hour", @"6 hours", @"24 hours", @"3 days", @"7 days", @"Until quit"]
            width:kControlRailW
         selected:clipMinIdx == NSNotFound ? 3 : (NSInteger)clipMinIdx
         onSelect:^(NSInteger index) {
             [CSPrefs setInteger:clipMins[(NSUInteger)index].integerValue forKey:CSClipboardRetentionMinutesKey];
             clipChanged();
             [weakSelf showTab:4];
         }],
        [self row:@"Maximum items" detail:nil
          choices:@[@"15 items", @"25 items", @"50 items", @"100 items"]
            width:kControlRailW
         selected:clipMaxIdx == NSNotFound ? 1 : (NSInteger)clipMaxIdx
         onSelect:^(NSInteger index) {
             [CSPrefs setInteger:clipMax[(NSUInteger)index].integerValue forKey:CSClipboardMaxItemsKey];
             clipChanged();
             [weakSelf showTab:4];
         }],
        [self row:@"Record" detail:nil
          choices:@[@"Text & images", @"Images only"]
            width:kControlRailW
         selected:[CSPrefs boolForKey:CSClipboardImagesOnlyKey] ? 1 : 0
         onSelect:^(NSInteger index) {
             [CSPrefs setBool:(index == 1) forKey:CSClipboardImagesOnlyKey];
             clipChanged();
         }],
        [self row:@"History storage" detail:nil control:clipStorage]
    ];
}

- (id<PreferencesWindowDelegate>)owner { return _owner; }

- (NSArray<CSSettingRow *> *)shortcutRows {
    NSMutableArray<CSSettingRow *> *rows = [NSMutableArray array];
    for (NSInteger i = 0; i < CSHotKeyActionCount; i++) {
        CSHotKeyAction action = (CSHotKeyAction)i;
        ShortcutRecorderView *recorder = [[ShortcutRecorderView alloc] initWithFrame:NSMakeRect(0, 0, 152.0, 28.0)];
        recorder.shortcut = [CSShortcut shortcutForAction:action];
        __weak typeof(self) weakSelf = self;
        __weak ShortcutRecorderView *weakRecorder = recorder;
        recorder.onShortcutChange = ^(CSShortcut *shortcut) {
            weakRecorder.shortcut = [weakSelf applyShortcut:shortcut toAction:action];
        };
        NSString *title = (action == CSHotKeyActionLastArea) ? @"Repeat last area" : [CSShortcut titleForAction:action];
        CSSettingRow *r = [self row:title detail:nil control:recorder];
        if (i == 0) {
            r = [self grouped:r header:@"Global hotkeys"];
        }
        [rows addObject:r];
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

- (NSString *)shortcutHelp { return @"Click any field and press a shortcut. Press ⌫ to clear. Press ⌘L in any editor to save to Library."; }

#pragma mark Layout

- (void)showTab:(NSInteger)index {
    gLastTab = index;
    _tabs.selectedIndex = index;
    _tabs.accentColor = (index == 2 || index == 3) ? [CSTheme videoAccent] : [CSTheme accent];
    [_toggleActions removeAllObjects];
    NSArray<CSSettingRow *> *rows;
    switch (index) {
        case 0: rows = [self generalRows]; break;
        case 1: rows = [self screenshotRows]; break;
        case 2: rows = [self videoRows]; break;
        case 3: rows = [self creatorRows]; break;
        case 4: rows = [self libraryRows]; break;
        default: rows = [self shortcutRows]; break;
    }

    // Group rows into section cards.
    NSMutableArray<NSMutableArray<CSSettingRow *> *> *groups = [NSMutableArray array];
    for (CSSettingRow *row in rows) {
        if (groups.count == 0 || row.startsGroup) {
            [groups addObject:[NSMutableArray array]];
        }
        [groups.lastObject addObject:row];
    }

    CGFloat sectionGap = 14.0;
    CGFloat headerH = 20.0;
    CGFloat body = 0.0;
    for (NSUInteger g = 0; g < groups.count; g++) {
        NSArray<CSSettingRow *> *grp = groups[g];
        if (grp.firstObject.sectionHeader.length > 0) {
            body += headerH;
        }
        for (CSSettingRow *row in grp) {
            body += (row.detail != nil ? kRow + 12.0 : kRow);
        }
        if (g + 1 < groups.count) {
            body += sectionGap;
        }
    }
    CGFloat footer = index == 5 ? 52.0 : 20.0;
    CGFloat height = kTop + body + footer;

    NSRect frame = self.frame;
    CGFloat top = NSMaxY(frame);
    [_page removeFromSuperview];
    [self setFrame:NSMakeRect(NSMinX(frame), top - height, kWidth, height) display:NO];
    _tabs.frame = NSMakeRect(kPad, height - 70.0, kWidth - kPad * 2.0, 32.0);

    _page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, height - kTop)];
    [self.contentView addSubview:_page];
    CGFloat y = height - kTop;
    CGFloat cardW = kWidth - kPad * 2.0;

    for (NSUInteger g = 0; g < groups.count; g++) {
        NSArray<CSSettingRow *> *grp = groups[g];
        NSString *hdrText = grp.firstObject.sectionHeader;
        if (hdrText.length > 0) {
            y -= headerH;
            NSTextField *hdr = [CSControls labelWithString:hdrText size:11.5 weight:NSFontWeightSemibold color:[CSTheme mutedText]];
            hdr.frame = NSMakeRect(kPad + 4.0, y + 5.0, cardW - 8.0, 14.0);
            [_page addSubview:hdr];
        }
        CGFloat cardH = 0.0;
        for (CSSettingRow *row in grp) {
            cardH += (row.detail != nil ? kRow + 12.0 : kRow);
        }
        y -= cardH;

        NSView *card = [[NSView alloc] initWithFrame:NSMakeRect(kPad, y, cardW, cardH)];
        card.wantsLayer = YES;
        card.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
        card.layer.cornerRadius = 10.0;
        card.layer.borderWidth = 1.0;
        card.layer.borderColor = [CSTheme subtleBorder].CGColor;
        [_page addSubview:card];

        CGFloat ry = cardH;
        for (NSUInteger r = 0; r < grp.count; r++) {
            CSSettingRow *row = grp[r];
            CGFloat rowHeight = row.detail != nil ? kRow + 12.0 : kRow;
            ry -= rowHeight;
            if (r > 0) {
                [card addSubview:[CSControls fillViewWithFrame:NSMakeRect(kCardPad, ry + rowHeight - 0.5, cardW - kCardPad * 2.0, 1.0)
                                                        color:[CSTheme subtleBorder]]];
            }
            CGFloat controlWidth = NSWidth(row.control.frame), controlHeight = NSHeight(row.control.frame);
            row.control.frame = NSMakeRect(cardW - kCardPad - controlWidth, ry + floor((rowHeight - controlHeight) / 2.0), controlWidth, controlHeight);
            [card addSubview:row.control];
            CGFloat labelWidth = cardW - kCardPad * 2.0 - controlWidth - 12.0;
            NSTextField *title = [CSControls labelWithString:row.title size:13.0 weight:NSFontWeightRegular color:[CSTheme text]];
            title.frame = NSMakeRect(kCardPad, row.detail != nil ? ry + 26.0 : ry + 11.0, labelWidth, 18.0);
            [card addSubview:title];
            if (row.detail != nil) {
                NSTextField *detail = [CSControls labelWithString:row.detail size:11.5 weight:NSFontWeightRegular color:[CSTheme mutedText]];
                detail.frame = NSMakeRect(kCardPad, ry + 9.0, labelWidth, 16.0);
                [card addSubview:detail];
            }
        }
        if (g + 1 < groups.count) {
            y -= sectionGap;
        }
    }
    _shortcutMessage = nil;
    if (index == 5) {
        _shortcutMessage = [NSTextField wrappingLabelWithString:[self shortcutHelp]];
        _shortcutMessage.font = [NSFont systemFontOfSize:11.5];
        _shortcutMessage.textColor = [CSTheme mutedText];
        _shortcutMessage.selectable = NO;
        _shortcutMessage.frame = NSMakeRect(kPad + 4.0, 12.0, cardW - 8.0, 32.0);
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
