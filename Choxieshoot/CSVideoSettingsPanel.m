#import "CSVideoSettingsPanel.h"
#import "CSControls.h"
#import "CSMediaDevices.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import "FaceCamBubbleWindow.h"

static const CGFloat kPanelWidth = 324.0;
static const CGFloat kPad = 14.0;
static const CGFloat kRowHeight = 32.0;

@interface CSVideoSettingsContentView : NSView
@end

@implementation CSVideoSettingsContentView
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)mouseDown:(NSEvent *)event {}
- (void)cursorUpdate:(NSEvent *)event { [[NSCursor arrowCursor] set]; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:[NSCursor arrowCursor]]; }
@end

@implementation CSVideoSettingsPanel {
    CSToggle *_faceCamToggle;
    CSPopUp *_cameraPopUp;
    CSSegments *_sizeSegments;
    CSSegments *_shapeSegments;
    CSSegments *_borderSegments;
    CSSegments *_zoomSegments;
    CSToggle *_mirrorToggle;

    CSToggle *_micToggle;
    CSPopUp *_micPopUp;
    CSToggle *_systemAudioToggle;
    CSPopUp *_outputPopUp;

    CSSegments *_countdownSegments;
    CSToggle *_cursorToggle;

    NSArray<CSMediaDevice *> *_cameras;
    NSArray<CSMediaDevice *> *_mics;
    NSArray<CSMediaDevice *> *_outputs;
    BOOL _reloading;
}

- (instancetype)init {
    self = [super initWithContentRect:NSMakeRect(0, 0, kPanelWidth, 440.0)
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.becomesKeyOnlyIfNeeded = YES;
    self.sharingType = NSWindowSharingNone;
    self.level = NSPopUpMenuWindowLevel - 1;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorIgnoresCycle;

    [self buildContent];
    [self reloadDevicesAndState];
    return self;
}

- (BOOL)canBecomeKeyWindow { return NO; }

- (void)notifyChanged {
    if (_reloading) {
        return;
    }
    if (self.onChanged != nil) {
        self.onChanged();
    }
}

- (void)buildContent {
    BOOL canRecordSystem = NO;
    if (@available(macOS 13.0, *)) { canRecordSystem = YES; }

    CGFloat headerH = 40.0;
    CGFloat faceCamRows = 7 * kRowHeight;
    CGFloat audioRows = (canRecordSystem ? 4 : 3) * kRowHeight;
    CGFloat recRows = 3 * kRowHeight;
    CGFloat sectionHeaders = 3 * 22.0;
    CGFloat dividers = 2 * 13.0;
    CGFloat bottomPad = 12.0;
    CGFloat totalH = headerH + sectionHeaders + faceCamRows + audioRows + recRows + dividers + bottomPad;

    [self setContentSize:NSMakeSize(kPanelWidth, totalH)];
    CSVideoSettingsContentView *root = [[CSVideoSettingsContentView alloc] initWithFrame:NSMakeRect(0, 0, kPanelWidth, totalH)];
    root.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    root.wantsLayer = YES;
    __block NSColor *coral = nil;
    __block NSColor *muted = nil;
    __block NSColor *borderCol = nil;
    [CSTheme drawForView:root block:^{
        root.layer.backgroundColor = [CSTheme hudSurface].CGColor;
        root.layer.borderColor = [CSTheme hudBorder].CGColor;
        coral = [CSTheme videoAccent];
        muted = [CSTheme mutedText];
        borderCol = [CSTheme hudBorder];
    }];
    root.layer.cornerRadius = CSRadiusLarge;
    root.layer.borderWidth = 1.0;
    self.contentView = root;

    __block CGFloat y = totalH;

    // Header
    y -= headerH;
    NSTextField *title = [CSControls labelWithString:@"Video & Devices" size:13.0 weight:NSFontWeightSemibold color:[NSColor whiteColor]];
    title.frame = NSMakeRect(kPad, y + 11.0, kPanelWidth - kPad * 2.0 - 30.0, 18.0);
    [root addSubview:title];
    CSButton *closeBtn = [CSButton buttonWithTitle:nil symbol:@"xmark" kind:CSButtonKindGhost target:self action:@selector(closeClicked:)];
    closeBtn.frame = NSMakeRect(kPanelWidth - kPad - 24.0, y + 8.0, 24.0, 24.0);
    closeBtn.symbolSize = 11.0;
    [root addSubview:closeBtn];

    // Helpers
    void (^addSectionHeader)(NSString *) = ^(NSString *text) {
        y -= 22.0;
        NSTextField *hdr = [CSControls labelWithString:text size:11.5 weight:NSFontWeightSemibold color:muted];
        hdr.frame = NSMakeRect(kPad, y + 4.0, kPanelWidth - kPad * 2.0, 14.0);
        [root addSubview:hdr];
    };
    void (^addDivider)(void) = ^{
        y -= 13.0;
        [root addSubview:[CSControls fillViewWithFrame:NSMakeRect(kPad, y + 6.0, kPanelWidth - kPad * 2.0, 1.0) color:borderCol]];
    };
    void (^addRow)(NSString *, NSView *) = ^(NSString *labelText, NSView *control) {
        y -= kRowHeight;
        CGFloat cw = NSWidth(control.frame);
        CGFloat ch = NSHeight(control.frame);
        control.frame = NSMakeRect(kPanelWidth - kPad - cw, y + floor((kRowHeight - ch) / 2.0), cw, ch);
        [root addSubview:control];
        NSTextField *lbl = [CSControls labelWithString:labelText size:12.0 weight:NSFontWeightRegular color:[NSColor colorWithWhite:1.0 alpha:0.9]];
        CGFloat lw = MAX(40.0, kPanelWidth - kPad * 2.0 - cw - 8.0);
        lbl.frame = NSMakeRect(kPad, y + 8.0, lw, 16.0);
        [root addSubview:lbl];
    };

    __weak typeof(self) weakSelf = self;

    // Face Cam section
    addSectionHeader(@"Face Cam");

    _faceCamToggle = [CSToggle toggleWithTarget:self action:@selector(toggleChanged:)];
    _faceCamToggle.accentColor = coral;
    addRow(@"Face cam", _faceCamToggle);

    _cameraPopUp = [[CSPopUp alloc] initWithFrame:NSMakeRect(0, 0, 194.0, 24.0)];
    _cameraPopUp.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < self->_cameras.count) ? self->_cameras[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSCameraDeviceIDKey];
        [self notifyChanged];
    };
    addRow(@"Camera", _cameraPopUp);

    _sizeSegments = [[CSSegments alloc] initWithFrame:NSMakeRect(0, 0, 126.0, 24.0)];
    _sizeSegments.labels = @[@"S", @"M", @"L"];
    _sizeSegments.accentColor = coral;
    _sizeSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        CGFloat sizes[3] = {CSFaceCamSizeSmall, CSFaceCamSizeMedium, CSFaceCamSizeLarge};
        [CSPrefs setInteger:(NSInteger)sizes[MIN(2, MAX(0, index))] forKey:CSFaceCamSizeKey];
        [self notifyChanged];
    };
    addRow(@"Size", _sizeSegments);

    _shapeSegments = [[CSSegments alloc] initWithFrame:NSMakeRect(0, 0, 186.0, 24.0)];
    _shapeSegments.labels = @[@"Circle", @"Square", @"Wide"];
    _shapeSegments.accentColor = coral;
    _shapeSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        [CSPrefs setInteger:index forKey:CSFaceCamShapeKey];
        [self notifyChanged];
    };
    addRow(@"Shape", _shapeSegments);

    _borderSegments = [[CSSegments alloc] initWithFrame:NSMakeRect(0, 0, 204.0, 24.0)];
    _borderSegments.labels = @[@"None", @"White", @"Coral", @"Dark"];
    _borderSegments.accentColor = coral;
    _borderSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        [CSPrefs setInteger:index forKey:CSFaceCamBorderKey];
        [self notifyChanged];
    };
    addRow(@"Border", _borderSegments);

    _zoomSegments = [[CSSegments alloc] initWithFrame:NSMakeRect(0, 0, 156.0, 24.0)];
    _zoomSegments.labels = @[@"1×", @"1.25×", @"1.5×"];
    _zoomSegments.accentColor = coral;
    _zoomSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        double zooms[3] = {1.0, 1.25, 1.5};
        [CSPrefs setDouble:zooms[MIN(2, MAX(0, index))] forKey:CSFaceCamZoomKey];
        [self notifyChanged];
    };
    addRow(@"Zoom", _zoomSegments);

    _mirrorToggle = [CSToggle toggleWithTarget:self action:@selector(toggleChanged:)];
    _mirrorToggle.accentColor = coral;
    addRow(@"Mirror", _mirrorToggle);

    addDivider();

    // Audio section
    addSectionHeader(@"Audio");

    _micToggle = [CSToggle toggleWithTarget:self action:@selector(toggleChanged:)];
    _micToggle.accentColor = coral;
    addRow(@"Microphone", _micToggle);

    _micPopUp = [[CSPopUp alloc] initWithFrame:NSMakeRect(0, 0, 194.0, 24.0)];
    _micPopUp.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        NSString *uid = (index > 0 && (NSUInteger)(index - 1) < self->_mics.count) ? self->_mics[(NSUInteger)(index - 1)].uniqueID : @"";
        [CSPrefs setString:uid forKey:CSMicrophoneDeviceIDKey];
        [self notifyChanged];
    };
    addRow(@"Input", _micPopUp);

    if (canRecordSystem) {
        _systemAudioToggle = [CSToggle toggleWithTarget:self action:@selector(toggleChanged:)];
        _systemAudioToggle.accentColor = coral;
        addRow(@"Mac sound", _systemAudioToggle);
    }

    _outputPopUp = [[CSPopUp alloc] initWithFrame:NSMakeRect(0, 0, 194.0, 24.0)];
    _outputPopUp.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        if (index >= 0 && (NSUInteger)index < self->_outputs.count) {
            [CSMediaDevices setDefaultAudioOutputDeviceWithUID:self->_outputs[(NSUInteger)index].uniqueID];
        }
        [self notifyChanged];
    };
    addRow(@"Output", _outputPopUp);

    addDivider();

    // Recording section
    addSectionHeader(@"Recording");

    _countdownSegments = [[CSSegments alloc] initWithFrame:NSMakeRect(0, 0, 144.0, 24.0)];
    _countdownSegments.labels = @[@"Off", @"3s", @"5s"];
    _countdownSegments.accentColor = coral;
    _countdownSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_reloading) { return; }
        NSInteger counts[3] = {0, 3, 5};
        [CSPrefs setInteger:counts[MIN(2, MAX(0, index))] forKey:CSVideoCountdownKey];
        [self notifyChanged];
    };
    addRow(@"Countdown", _countdownSegments);

    _cursorToggle = [CSToggle toggleWithTarget:self action:@selector(toggleChanged:)];
    _cursorToggle.accentColor = coral;
    addRow(@"Show pointer", _cursorToggle);

    CSButton *creatorBtn = [CSButton buttonWithTitle:@"Creator…" symbol:@"slider.horizontal.3" kind:CSButtonKindPlain target:self action:@selector(openCreatorClicked:)];
    creatorBtn.accentColor = coral;
    creatorBtn.symbolSize = 11.0;
    creatorBtn.frame = NSMakeRect(0, 0, MAX(96.0, [creatorBtn fittingWidth]), 24.0);
    addRow(@"Advanced", creatorBtn);
}

- (void)openCreatorClicked:(id)sender {
    [self hidePanel];
    if (self.onOpenCreatorSettings != nil) {
        self.onOpenCreatorSettings();
    }
}

- (void)toggleChanged:(CSToggle *)sender {
    if (_reloading) {
        return;
    }
    sender.needsDisplay = YES;
    if (sender == _faceCamToggle) {
        [CSPrefs setBool:sender.on forKey:CSRecordCameraKey];
    } else if (sender == _mirrorToggle) {
        [CSPrefs setBool:sender.on forKey:CSFaceCamMirroredKey];
    } else if (sender == _micToggle) {
        [CSPrefs setBool:sender.on forKey:CSRecordMicrophoneKey];
    } else if (sender == _systemAudioToggle) {
        [CSPrefs setBool:sender.on forKey:CSRecordSystemAudioKey];
    } else if (sender == _cursorToggle) {
        [CSPrefs setBool:sender.on forKey:CSVideoRecordCursorKey];
    }
    [self notifyChanged];
}

- (void)closeClicked:(id)sender {
    [self hidePanel];
    if (self.onClose != nil) {
        self.onClose();
    }
}

- (void)reloadDevicesAndState {
    _reloading = YES;

    _cameras = [CSMediaDevices videoInputDevices];
    _mics = [CSMediaDevices audioInputDevices];
    _outputs = [CSMediaDevices audioOutputDevices];

    _faceCamToggle.on = [CSPrefs boolForKey:CSRecordCameraKey];

    NSMutableArray<NSString *> *camItems = [NSMutableArray arrayWithObject:@"Default Camera"];
    NSString *savedCam = [CSPrefs stringForKey:CSCameraDeviceIDKey] ?: @"";
    NSInteger camIndex = 0;
    for (NSUInteger i = 0; i < _cameras.count; i++) {
        [camItems addObject:_cameras[i].name];
        if (savedCam.length > 0 && [_cameras[i].uniqueID isEqualToString:savedCam]) {
            camIndex = (NSInteger)i + 1;
        }
    }
    _cameraPopUp.items = camItems;
    _cameraPopUp.selectedIndex = camIndex;

    CGFloat size = [CSPrefs integerForKey:CSFaceCamSizeKey] ?: CSFaceCamSizeMedium;
    _sizeSegments.selectedIndex = (size < 170.0) ? 0 : (size > 240.0 ? 2 : 1);

    _shapeSegments.selectedIndex = MIN(2, MAX(0, [CSPrefs integerForKey:CSFaceCamShapeKey]));
    _borderSegments.selectedIndex = MIN(3, MAX(0, [CSPrefs integerForKey:CSFaceCamBorderKey]));

    double zoom = [CSPrefs doubleForKey:CSFaceCamZoomKey];
    if (zoom <= 0.0) { zoom = 1.0; }
    _zoomSegments.selectedIndex = (zoom >= 1.38) ? 2 : (zoom >= 1.12 ? 1 : 0);

    _mirrorToggle.on = [CSPrefs boolForKey:CSFaceCamMirroredKey];

    _micToggle.on = [CSPrefs boolForKey:CSRecordMicrophoneKey];

    NSMutableArray<NSString *> *micItems = [NSMutableArray arrayWithObject:@"System Default"];
    NSString *savedMic = [CSPrefs stringForKey:CSMicrophoneDeviceIDKey] ?: @"";
    NSInteger micIndex = 0;
    for (NSUInteger i = 0; i < _mics.count; i++) {
        [micItems addObject:_mics[i].name];
        if (savedMic.length > 0 && [_mics[i].uniqueID isEqualToString:savedMic]) {
            micIndex = (NSInteger)i + 1;
        }
    }
    _micPopUp.items = micItems;
    _micPopUp.selectedIndex = micIndex;

    if (_systemAudioToggle != nil) {
        _systemAudioToggle.on = [CSPrefs boolForKey:CSRecordSystemAudioKey];
    }

    if (_outputs.count > 0) {
        NSMutableArray<NSString *> *outItems = [NSMutableArray array];
        NSInteger outIndex = 0;
        for (NSUInteger i = 0; i < _outputs.count; i++) {
            [outItems addObject:_outputs[i].name];
            if (_outputs[i].isDefault) {
                outIndex = (NSInteger)i;
            }
        }
        _outputPopUp.items = outItems;
        _outputPopUp.selectedIndex = outIndex;
    } else {
        _outputPopUp.items = @[@"System Default"];
        _outputPopUp.selectedIndex = 0;
    }

    NSInteger cd = [CSPrefs integerForKey:CSVideoCountdownKey];
    _countdownSegments.selectedIndex = (cd == 3) ? 1 : (cd == 5 ? 2 : 0);
    _cursorToggle.on = [CSPrefs boolForKey:CSVideoRecordCursorKey];

    _reloading = NO;
}

- (void)showBelowScreenRect:(NSRect)anchorRect onScreen:(NSScreen *)screen {
    [self reloadDevicesAndState];
    NSSize panelSize = self.frame.size;
    NSRect vis = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1280, 800);

    CGFloat x = floor(NSMidX(anchorRect) - panelSize.width / 2.0);
    x = MIN(MAX(x, NSMinX(vis) + 8.0), NSMaxX(vis) - panelSize.width - 8.0);
    CGFloat y = NSMinY(anchorRect) - panelSize.height - 8.0;
    if (y < NSMinY(vis) + 8.0) {
        y = NSMaxY(anchorRect) + 8.0;
    }
    y = MIN(MAX(y, NSMinY(vis) + 8.0), NSMaxY(vis) - panelSize.height - 8.0);
    [self setFrameOrigin:NSMakePoint(x, floor(y))];
    [self orderFrontRegardless];
}

- (void)hidePanel {
    [self orderOut:nil];
}

@end
