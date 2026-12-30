#import "AppDelegate.h"
#import "CSClipboardHistory.h"
#import "CSImageOutput.h"
#import "CSMediaDevices.h"
#import "CSNotice.h"
#import "CSShortcut.h"
#import "CSStudioServer.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import "ClipboardHistoryWindow.h"
#import "EditorWindow.h"
#import "FaceCamBubbleWindow.h"
#import "FaceCamRecorder.h"
#import "LauncherWindow.h"
#import "PreferencesWindow.h"
#import "QuickTextOverlay.h"
#import "RecordingControlWindow.h"
#import "ScreenPermission.h"
#import "TextRecognizer.h"
#import "VideoPreviewWindow.h"
#import "VideoRecorder.h"
#import <Carbon/Carbon.h>
#import <malloc/malloc.h>

static EventHotKeyRef gHotKeys[CSHotKeyActionCount];

@interface AppDelegate () <PreferencesWindowDelegate, NSMenuDelegate>
@property (nonatomic, strong, readwrite, nullable) CaptureOverlay *overlay;
- (void)performHotKey:(CSHotKeyAction)action;
@end

static OSStatus HandleHotKey(EventHandlerCallRef next, EventRef event, void *context) {
    EventHotKeyID identifier;
    GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(identifier), NULL, &identifier);
    AppDelegate *delegate = (__bridge AppDelegate *)context;
    dispatch_async(dispatch_get_main_queue(), ^{ [delegate performHotKey:(CSHotKeyAction)identifier.id]; });
    return noErr;
}

@implementation AppDelegate {
    NSStatusItem *_statusItem;
    LauncherWindow *_launcher;
    PreferencesWindow *_preferences;
    ClipboardHistoryWindow *_clipboardWindow;
    QuickTextOverlay *_quickTextOverlay;
    NSMutableArray<EditorWindow *> *_editors;
    NSMutableArray<VideoPreviewWindow *> *_videoEditors;
    NSMutableArray<NSWindow *> *_hiddenWindows;
    VideoRecorder *_recorder;
    FaceCamRecorder *_faceCamRecorder;
    RecordingControlWindow *_recordingBar;
    FaceCamBubbleWindow *_faceCamWindow;
    NSTimer *_delayTimer;
    NSTimer *_faceCamCountdownTimer;
    BOOL _testMode;
    BOOL _dockFallbackActive;
    id _statusWindowObserver;
    id _screenObserver;
}

- (instancetype)init {
    if ((self = [super init])) {
        _editors = [NSMutableArray array];
        _videoEditors = [NSMutableArray array];
        _hiddenWindows = [NSMutableArray array];
        _testMode = getenv("CS_TEST_MODE") != NULL;
    }
    return self;
}

- (NSArray<EditorWindow *> *)editors { return [_editors copy]; }

#pragma mark - Launch and quit

/// macOS starts login items with this marker. Nobody wants a window in their face after logging in.
static BOOL WasOpenedAtLogin(void) {
    NSAppleEventDescriptor *event = [NSAppleEventManager sharedAppleEventManager].currentAppleEvent;
    return event.eventID == kAEOpenApplication &&
           [event paramDescriptorForKeyword:keyAEPropData].enumCodeValue == keyAELaunchedAsLogInItem;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    BOOL atLogin = WasOpenedAtLogin();
    [CSTheme applyAppearancePreference];
    if (_testMode) {
        return;
    }
    [self applyActivationPolicy];
    [self buildMainMenu];
    [self updateStatusItem];
    [self registerHotKeys];
    [self removeStaleFiles];
    [[CSClipboardHistory sharedHistory] startMonitoring];
    __weak typeof(self) weakSelf = self;
    _screenObserver = [[NSNotificationCenter defaultCenter] addObserverForName:NSApplicationDidChangeScreenParametersNotification
                                                                        object:nil
                                                                         queue:[NSOperationQueue mainQueue]
                                                                    usingBlock:^(NSNotification *note) {
        [weakSelf updateDockFallback];
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf updateDockFallback];
    });

    BOOL needsPermission = ![ScreenPermission isGranted];
    if (needsPermission || (!atLogin && [CSPrefs boolForKey:CSShowLauncherKey])) {
        [self showLauncher:nil];
    }
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"CSAutoRequestOnLaunch"]) {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"CSAutoRequestOnLaunch"];
        [ScreenPermission request];
    }
    // Starting up leaves a few megabytes of freed memory behind. Give it back once things have settled.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self trimMemoryIfIdle]; });
}

- (void)applyActivationPolicy {
    BOOL dock = [CSPrefs boolForKey:CSShowDockIconKey] || _dockFallbackActive;
    NSApplicationActivationPolicy policy = dock ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory;
    if (NSApp.activationPolicy != policy) {
        [NSApp setActivationPolicy:policy];
    }
}

- (BOOL)isStatusItemHidden {
    if (_statusItem == nil) {
        return YES;
    }
    NSWindow *window = _statusItem.button.window;
    if (window == nil) {
        return YES;
    }
    if ((window.occlusionState & NSWindowOcclusionStateVisible) == 0) {
        return YES;
    }
    NSRect frame = window.frame;
    if (NSWidth(frame) < 1.0 || NSHeight(frame) < 1.0) {
        return YES;
    }
    NSScreen *screen = window.screen ?: [NSScreen mainScreen];
    if (screen == nil) {
        return NO;
    }
    if (NSMaxX(frame) <= NSMinX(screen.frame) || NSMinX(frame) >= NSMaxX(screen.frame)) {
        return YES;
    }
    if (@available(macOS 12.0, *)) {
        if (NSWidth(screen.auxiliaryTopRightArea) > 0.0 && NSMinX(frame) < NSMinX(screen.auxiliaryTopRightArea) - 1.0) {
            return YES;
        }
    }
    return NO;
}

- (void)updateDockFallback {
    if (_testMode) {
        return;
    }
    BOOL fallback = [CSPrefs boolForKey:CSShowMenuBarIconKey] && ![CSPrefs boolForKey:CSShowDockIconKey] && [self isStatusItemHidden];
    if (_dockFallbackActive != fallback) {
        _dockFallbackActive = fallback;
        [self applyActivationPolicy];
    }
}

/// Recordings that were abandoned and clipboard copies nobody can still be pasting.
- (void)removeStaleFiles {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
        NSFileManager *files = [NSFileManager defaultManager];
        NSURL *temporary = [NSURL fileURLWithPath:NSTemporaryDirectory()];
        NSMutableArray<NSURL *> *candidates = [NSMutableArray array];
        NSArray *keys = @[NSURLContentModificationDateKey];
        for (NSURL *url in [files contentsOfDirectoryAtURL:temporary includingPropertiesForKeys:keys options:0 error:nil]) {
            if ([url.lastPathComponent hasPrefix:@"Choxieshoot-Recording-"] ||
                [url.lastPathComponent hasPrefix:@"Choxieshoot-FaceCam-"]) {
                [candidates addObject:url];
            }
        }
        NSURL *clipboard = [temporary URLByAppendingPathComponent:@"Choxieshoot Clipboard"];
        [candidates addObjectsFromArray:[files contentsOfDirectoryAtURL:clipboard includingPropertiesForKeys:keys options:0 error:nil] ?: @[]];
        for (NSURL *url in candidates) {
            NSDate *modified = nil;
            [url getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil];
            if (modified != nil && -modified.timeIntervalSinceNow > 3.0 * 24.0 * 3600.0) {
                [files removeItemAtURL:url error:nil];
            }
        }
        [[CSStudioServer sharedServer] cleanExpiredLibrarySessions];
    });
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return NO; }

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible {
    [self showLauncher:nil];
    return NO;
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    if (_launcher.isVisible) {
        [ScreenPermission invalidate];
        [_launcher setPermissionGranted:[ScreenPermission isGranted]];
    }
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    NSInteger unsaved = (_recorder != nil || _faceCamRecorder != nil) ? 1 : 0;
    for (VideoPreviewWindow *window in _videoEditors) {
        unsaved += window.isUnsavedRecording ? 1 : 0;
    }
    if (unsaved == 0) {
        return NSTerminateNow;
    }
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = (_recorder != nil || _faceCamRecorder != nil) ? @"You are still recording" : @"You have a recording you have not saved";
    alert.informativeText = @"Quitting now throws it away.";
    [alert addButtonWithTitle:@"Keep Open"];
    [alert addButtonWithTitle:@"Quit Anyway"];
    return [alert runModal] == NSAlertSecondButtonReturn ? NSTerminateNow : NSTerminateCancel;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    if (_statusWindowObserver != nil) {
        [[NSNotificationCenter defaultCenter] removeObserver:_statusWindowObserver];
        _statusWindowObserver = nil;
    }
    if (_screenObserver != nil) {
        [[NSNotificationCenter defaultCenter] removeObserver:_screenObserver];
        _screenObserver = nil;
    }
    [_faceCamCountdownTimer invalidate];
    _faceCamCountdownTimer = nil;
    [_recorder cancelRecording];
    [_faceCamRecorder cancelRecording];
    _faceCamRecorder = nil;
    [_recordingBar dismissAllOverlays];
    [_quickTextOverlay dismiss];
    _quickTextOverlay = nil;
    [_faceCamWindow dismissAll];
    _faceCamWindow = nil;
    [[CSClipboardHistory sharedHistory] handleAppWillTerminate];
    [[CSStudioServer sharedServer] stop];
}

- (BOOL)application:(NSApplication *)sender openFile:(NSString *)filename {
    if (![@[@"mp4", @"mov", @"m4v"] containsObject:filename.pathExtension.lowercaseString]) {
        return NO;
    }
    [self openVideoEditorWithURL:[NSURL fileURLWithPath:filename] screenRect:[self mouseScreen].visibleFrame];
    return YES;
}

/// Hands memory back once there is nothing left to edit.
- (void)trimMemoryIfIdle {
    if (_editors.count == 0 && _videoEditors.count == 0 && self.overlay == nil && _recorder == nil && _faceCamRecorder == nil && _clipboardWindow == nil && _quickTextOverlay == nil) {
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
        malloc_zone_pressure_relief(NULL, 0);
    }
}

- (NSScreen *)mouseScreen {
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect([NSEvent mouseLocation], screen.frame)) {
            return screen;
        }
    }
    return [NSScreen mainScreen];
}

#pragma mark - Menus

- (NSMenuItem *)item:(NSString *)title action:(SEL)action key:(NSString *)key {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    if ([self respondsToSelector:action]) {
        item.target = self;
    }
    return item;
}

/// An item that shows the global shortcut the user picked for it.
- (NSMenuItem *)item:(NSString *)title action:(SEL)action hotKey:(CSHotKeyAction)hotKey symbol:(NSString *)symbol {
    CSShortcut *shortcut = [CSShortcut shortcutForAction:hotKey];
    NSMenuItem *item = [self item:title action:action key:[shortcut menuKeyEquivalent] ?: @""];
    if (item.keyEquivalent.length > 0) {
        item.keyEquivalentModifierMask = [shortcut menuModifiers];
    }
    item.image = [CSTheme symbol:symbol size:13.0 weight:NSFontWeightRegular];
    return item;
}

- (void)fillCaptureItems:(NSMenu *)menu {
    [menu addItem:[self item:@"Capture Area" action:@selector(takeScreenshot:) hotKey:CSHotKeyActionArea symbol:@"rectangle.dashed"]];
    [menu addItem:[self item:@"Capture Full Screen" action:@selector(captureFullScreen:) hotKey:CSHotKeyActionFullScreen symbol:@"display"]];
    [menu addItem:[self item:@"Capture Last Area" action:@selector(captureLastArea:) hotKey:CSHotKeyActionLastArea symbol:@"arrow.clockwise"]];
    NSMenuItem *delayed = [self item:[NSString stringWithFormat:@"Capture in %ld Seconds", (long)[self delaySeconds]]
                              action:@selector(takeDelayedScreenshot:) key:@""];
    delayed.image = [CSTheme symbol:@"timer" size:13.0 weight:NSFontWeightRegular];
    [menu addItem:delayed];
    [menu addItem:[self item:@"Copy Text from Screen" action:@selector(captureText:) hotKey:CSHotKeyActionText symbol:@"text.viewfinder"]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self item:@"Record Video" action:@selector(recordVideo:) hotKey:CSHotKeyActionVideo symbol:@"record.circle"]];
    NSMenuItem *faceCamItem = [self item:(_faceCamRecorder != nil ? @"Stop Face Cam Recording" : @"Record Face Cam (Background)")
                                  action:@selector(recordFaceCamFullScreen:) key:@""];
    faceCamItem.image = [CSTheme symbol:(_faceCamRecorder != nil ? @"stop.circle.fill" : @"web.camera") size:13.0 weight:NSFontWeightRegular];
    [menu addItem:faceCamItem];
    NSMenuItem *creatorItem = [self item:@"Creator Settings…" action:@selector(openCreatorSettings:) key:@""];
    creatorItem.image = [CSTheme symbol:@"slider.horizontal.3" size:13.0 weight:NSFontWeightRegular];
    [menu addItem:creatorItem];
    NSMenuItem *open = [self item:@"Edit a Video…" action:@selector(openVideo:) key:@""];
    open.image = [CSTheme symbol:@"film" size:13.0 weight:NSFontWeightRegular];
    [menu addItem:open];
    [menu addItem:[self item:@"Open Studio Library…" action:@selector(openStudioLibrary:) hotKey:CSHotKeyActionOpenLibrary symbol:@"square.grid.2x2"]];
    [menu addItem:[self item:@"Clipboard History…" action:@selector(toggleClipboardHistory:) hotKey:CSHotKeyActionClipboardHistory symbol:@"doc.on.clipboard"]];
}

- (void)openStudioLibrary:(nullable id)sender {
    NSError *error = nil;
    CSStudioServer *server = [CSStudioServer sharedServer];
    if (![server ensureStartedWithError:&error] || server.baseURL == nil) {
        [CSNotice showMessage:error.localizedDescription ?: @"Could not start Browser Studio."];
        return;
    }
    [[NSWorkspace sharedWorkspace] openURL:server.baseURL];
}

/// Built when opened, so shortcuts and the delay are always current.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self fillCaptureItems:menu];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self item:@"Open Choxieshoot" action:@selector(showLauncher:) key:@""]];
    [menu addItem:[self item:@"Settings…" action:@selector(showPreferences:) key:@","]];
    [menu addItem:[self item:@"About Choxieshoot" action:@selector(showAbout:) key:@""]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self item:@"Quit Choxieshoot" action:@selector(terminate:) key:@"q"]];
}

- (NSMenu *)applicationDockMenu:(NSApplication *)sender {
    NSMenu *menu = [[NSMenu alloc] init];
    [self fillCaptureItems:menu];
    return menu;
}

- (void)buildMainMenu {
    NSMenu *bar = [[NSMenu alloc] init];
    NSMenu *(^add)(NSString *) = ^NSMenu *(NSString *title) {
        NSMenuItem *holder = [[NSMenuItem alloc] init];
        holder.submenu = [[NSMenu alloc] initWithTitle:title];
        [bar addItem:holder];
        return holder.submenu;
    };
    NSMenu *app = add(@"Choxieshoot");
    [app addItem:[self item:@"About Choxieshoot" action:@selector(showAbout:) key:@""]];
    [app addItem:[self item:@"Settings…" action:@selector(showPreferences:) key:@","]];
    [app addItem:[NSMenuItem separatorItem]];
    [app addItem:[self item:@"Hide Choxieshoot" action:@selector(hide:) key:@"h"]];
    [app addItem:[self item:@"Quit Choxieshoot" action:@selector(terminate:) key:@"q"]];

    NSMenu *file = add(@"File");
    [file addItem:[self item:@"New Screenshot" action:@selector(takeScreenshot:) key:@"n"]];
    [file addItem:[self item:@"Record Video" action:@selector(recordVideo:) key:@"r"]];
    [file addItem:[self item:@"Edit a Video…" action:@selector(openVideo:) key:@"o"]];
    [file addItem:[NSMenuItem separatorItem]];
    [file addItem:[self item:@"Close" action:@selector(performClose:) key:@"w"]];

    NSMenu *edit = add(@"Edit");
    [edit addItem:[self item:@"Undo" action:@selector(undo:) key:@"z"]];
    [edit addItem:[self item:@"Redo" action:@selector(redo:) key:@"Z"]];
    [edit addItem:[NSMenuItem separatorItem]];
    [edit addItem:[self item:@"Cut" action:@selector(cut:) key:@"x"]];
    [edit addItem:[self item:@"Copy" action:@selector(copy:) key:@"c"]];
    [edit addItem:[self item:@"Paste" action:@selector(paste:) key:@"v"]];
    [edit addItem:[self item:@"Select All" action:@selector(selectAll:) key:@"a"]];

    NSMenu *window = add(@"Window");
    [window addItem:[self item:@"Minimize" action:@selector(performMiniaturize:) key:@"m"]];
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = window;
}

- (void)updateStatusItem {
    BOOL recordingAny = (_recorder != nil || _faceCamRecorder != nil);
    if (![CSPrefs boolForKey:CSShowMenuBarIconKey] && !recordingAny) {
        if (_statusWindowObserver != nil) {
            [[NSNotificationCenter defaultCenter] removeObserver:_statusWindowObserver];
            _statusWindowObserver = nil;
        }
        if (_statusItem != nil) {
            [[NSStatusBar systemStatusBar] removeStatusItem:_statusItem];
            _statusItem = nil;
        }
        return;
    }
    if (_statusItem == nil) {
        _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
        _statusItem.button.imagePosition = NSImageLeading;
        _statusItem.button.font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
        if (_statusWindowObserver == nil && _statusItem.button.window != nil) {
            __weak typeof(self) weakSelf = self;
            _statusWindowObserver = [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowDidChangeOcclusionStateNotification
                                                                                      object:_statusItem.button.window
                                                                                       queue:[NSOperationQueue mainQueue]
                                                                                  usingBlock:^(NSNotification *note) {
                [weakSelf updateDockFallback];
            }];
        }
    }
    NSStatusBarButton *button = _statusItem.button;
    if (recordingAny) {
        // While recording, the menu bar icon is a stop button.
        _statusItem.menu = nil;
        button.image = [CSTheme symbol:@"stop.circle.fill" size:14.0 weight:NSFontWeightMedium];
        button.contentTintColor = [CSTheme videoAccent];
        button.toolTip = _faceCamRecorder != nil ? @"Stop face cam recording" : @"Stop recording";
        button.target = self;
        button.action = @selector(stopRecording:);
    } else {
        button.image = [CSTheme symbol:@"viewfinder" size:14.0 weight:NSFontWeightMedium];
        button.contentTintColor = nil;
        button.title = @"";
        button.toolTip = @"Choxieshoot";
        button.action = NULL;
        if (_statusItem.menu == nil) {
            NSMenu *menu = [[NSMenu alloc] init];
            menu.delegate = self;
            _statusItem.menu = menu;
        }
    }
}

- (void)showAbout:(nullable id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp orderFrontStandardAboutPanelWithOptions:@{
        NSAboutPanelOptionCredits: [[NSAttributedString alloc] initWithString:@"Screenshots and screen recordings that stay on your Mac.\ngithub.com/Choxie77/Choxieshoot"
                                                                  attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:11.0],
                                                                               NSForegroundColorAttributeName: [NSColor secondaryLabelColor]}]
    }];
}

#pragma mark - Global shortcuts

- (void)registerHotKeys {
    static BOOL installed = NO;
    if (!installed) {
        EventTypeSpec type = {kEventClassKeyboard, kEventHotKeyPressed};
        InstallEventHandler(GetApplicationEventTarget(), HandleHotKey, 1, &type, (__bridge void *)self, NULL);
        installed = YES;
    }
    for (NSInteger action = 0; action < CSHotKeyActionCount; action++) {
        [self registerShortcut:[CSShortcut shortcutForAction:(CSHotKeyAction)action] forAction:(CSHotKeyAction)action];
    }
}

- (BOOL)registerShortcut:(nullable CSShortcut *)shortcut forAction:(CSHotKeyAction)action {
    if (gHotKeys[action] != NULL) {
        UnregisterEventHotKey(gHotKeys[action]);
        gHotKeys[action] = NULL;
    }
    if (shortcut == nil) {
        return YES;
    }
    EventHotKeyID identifier = {'CHXS', (UInt32)action};
    return RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, identifier,
                               GetApplicationEventTarget(), 0, &gHotKeys[action]) == noErr;
}

- (void)performHotKey:(CSHotKeyAction)action {
    if (_recorder != nil || _faceCamRecorder != nil) {
        [self stopRecording:nil];
        return;
    }
    switch (action) {
        case CSHotKeyActionArea: [self takeScreenshot:nil]; break;
        case CSHotKeyActionFullScreen: [self captureFullScreen:nil]; break;
        case CSHotKeyActionVideo: [self recordVideo:nil]; break;
        case CSHotKeyActionText: [self captureText:nil]; break;
        case CSHotKeyActionLastArea: [self captureLastArea:nil]; break;
        case CSHotKeyActionClipboardHistory: [self toggleClipboardHistory:nil]; break;
        case CSHotKeyActionOpenLibrary: [self openStudioLibrary:nil]; break;
        case CSHotKeyActionCount: break;
    }
}

#pragma mark - Capture

- (void)takeScreenshot:(nullable id)sender { [self beginCapture:CSCaptureModeScreenshot]; }
- (void)captureText:(nullable id)sender { [self beginCapture:CSCaptureModeText]; }
- (void)recordVideo:(nullable id)sender { [self beginCapture:CSCaptureModeVideo]; }

- (NSRect)lastArea {
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:CSLastAreaKey];
    NSRect area = saved != nil ? NSRectFromString(saved) : NSZeroRect;
    // The screen it was on may be gone.
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSContainsRect(NSInsetRect(screen.frame, -1.0, -1.0), area) && !NSIsEmptyRect(area)) {
            return area;
        }
    }
    return NSZeroRect;
}

- (void)beginCapture:(CSCaptureMode)mode {
    if (self.overlay != nil) {
        self.overlay.mode = mode;
        return;
    }
    if (_recorder != nil || _faceCamRecorder != nil) {
        [self stopRecording:nil];
        return;
    }
    [self cancelDelay];
    [_quickTextOverlay dismiss];
    _quickTextOverlay = nil;
    __weak typeof(self) weakSelf = self;
    // Creating the overlay freezes the screen, so do it before touching any window.
    CaptureOverlay *overlay = [[CaptureOverlay alloc] initWithMode:mode completion:^(CSCaptureResult *result) {
        __strong typeof(weakSelf) self = weakSelf;
        [self showOwnWindows];
        if (result != nil) {
            [self handleCaptureResult:result];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.overlay = nil;
            [self trimMemoryIfIdle];
        });
    }];
    overlay.lastArea = [self lastArea];
    overlay.onRequestFullFrameFaceCam = ^{
        [weakSelf recordFaceCamFullScreen:nil];
    };
    self.overlay = overlay;
    [CSNotice dismiss];
    [_launcher close];
    [self hideOwnWindows];
    [overlay show];
}

/// Makes our windows see-through instead of ordering them out. Ordering them back in is what used to push
/// earlier screenshots behind every other window.
- (void)hideOwnWindows {
    NSMutableArray<NSWindow *> *windows = [NSMutableArray arrayWithArray:_editors];
    [windows addObjectsFromArray:_videoEditors];
    if (_preferences != nil) {
        [windows addObject:_preferences];
    }
    if (_clipboardWindow != nil) {
        [windows addObject:_clipboardWindow];
    }
    for (NSWindow *window in windows) {
        if (!window.isVisible) {
            continue;
        }
        for (NSWindow *part in [@[window] arrayByAddingObjectsFromArray:window.childWindows ?: @[]]) {
            part.alphaValue = 0.0;
            [_hiddenWindows addObject:part];
        }
    }
}

- (void)showOwnWindows {
    for (NSWindow *window in _hiddenWindows) {
        window.alphaValue = 1.0;
    }
    [_hiddenWindows removeAllObjects];
}

- (void)captureArea:(NSRect)area {
    CSCaptureResult *result = [[CSCaptureResult alloc] init];
    result.mode = CSCaptureModeScreenshot;
    result.screenRect = area;
    result.image = CSCaptureArea(area);
    [_launcher close];
    [self handleCaptureResult:result];
}

- (void)captureFullScreen:(nullable id)sender {
    if (self.overlay == nil) {
        [self captureArea:[self mouseScreen].frame];
    }
}

- (void)captureLastArea:(nullable id)sender {
    NSRect area = [self lastArea];
    if (self.overlay != nil) {
        return;
    }
    NSIsEmptyRect(area) ? [self takeScreenshot:nil] : [self captureArea:area];
}

- (NSInteger)delaySeconds { return MAX(1, [CSPrefs integerForKey:CSDelaySecondsKey]); }

- (void)cancelDelay {
    [_delayTimer invalidate];
    _delayTimer = nil;
}

- (void)takeDelayedScreenshot:(nullable id)sender {
    [_launcher close];
    [self cancelDelay];
    __block NSInteger remaining = [self delaySeconds];
    [CSNotice showMessage:[NSString stringWithFormat:@"Capturing in %ld", (long)remaining]];
    __weak typeof(self) weakSelf = self;
    _delayTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        remaining--;
        if (remaining > 0) {
            [CSNotice showMessage:[NSString stringWithFormat:@"Capturing in %ld", (long)remaining]];
        } else {
            [timer invalidate];
            [weakSelf takeScreenshot:nil];
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:_delayTimer forMode:NSRunLoopCommonModes];
}

- (void)handleCaptureResult:(CSCaptureResult *)result {
    if (!_testMode) {
        [ScreenPermission invalidate];
        if (![ScreenPermission isGranted]) {
            [self showLauncher:nil];
            [_launcher highlightPermission];
            CGRequestScreenCaptureAccess();
            return;
        }
        [[NSUserDefaults standardUserDefaults] setObject:NSStringFromRect(result.screenRect) forKey:CSLastAreaKey];
    }
    if (result.mode == CSCaptureModeVideo) {
        [self startRecording:result.screenRect faceCamWindow:result.faceCamWindow];
        return;
    }
    if (result.image == nil) {
        [CSNotice showMessage:@"Nothing could be captured there"];
        return;
    }
    if ([CSPrefs boolForKey:CSPlaySoundKey]) {
        [[NSSound soundNamed:@"Tink"] play];
    }
    if (result.mode == CSCaptureModeText) {
        [self copyTextFromImage:result.image screenRect:result.screenRect];
        return;
    }

    NSImage *image = result.image;
    NSRect rect = result.screenRect;
    CSAfterCapture after = (CSAfterCapture)[CSPrefs integerForKey:CSAfterCaptureKey];
    if (after == CSAfterCaptureEdit || after == CSAfterCaptureEditAndCopy) {
        [self openEditorWithImage:image screenRect:rect];
        if (after == CSAfterCaptureEditAndCopy && [CSImageOutput copyImage:image]) {
            [_editors.lastObject showToast:@"Copied to clipboard" duration:1.6];
        }
        return;
    }

    BOOL copied = (after == CSAfterCaptureCopy || after == CSAfterCaptureCopyAndSave) && [CSImageOutput copyImage:image];
    NSURL *saved = nil;
    if (after == CSAfterCaptureSave || after == CSAfterCaptureCopyAndSave) {
        NSError *error = nil;
        saved = [CSImageOutput saveToFolder:image error:&error];
        if (saved == nil) {
            [self showSaveError:error];
        }
    }
    [self noticeForImage:image screenRect:rect copied:copied savedTo:saved];
}

- (void)showSaveError:(nullable NSError *)error {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"The screenshot could not be saved";
    alert.informativeText = error.localizedDescription ?: @"Check the save folder in Settings.";
    [alert runModal];
}

- (void)noticeForImage:(NSImage *)image screenRect:(NSRect)rect copied:(BOOL)copied savedTo:(nullable NSURL *)url {
    if (!copied && url == nil) {
        return;
    }
    NSString *folder = url.URLByDeletingLastPathComponent.lastPathComponent;
    NSString *message = url == nil ? @"Copied"
        : (copied ? [NSString stringWithFormat:@"Copied, saved to %@", folder] : [NSString stringWithFormat:@"Saved to %@", folder]);
    if (![CSPrefs boolForKey:CSShowThumbnailKey]) {
        [CSNotice showMessage:message];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [CSNotice showImage:image message:message fileURL:url onOpen:^{ [weakSelf openEditorWithImage:image screenRect:rect]; }];
}

- (void)copyTextFromImage:(NSImage *)image screenRect:(NSRect)screenRect {
    // Blazing-fast standalone overlay: scans in-process, highlights detected blocks right on screen,
    // auto-copies immediately, and shows a compact result pill without opening EditorWindow.
    [_quickTextOverlay dismiss];
    QuickTextOverlay *overlay = [[QuickTextOverlay alloc] initWithScreenRect:screenRect image:image];
    __weak typeof(self) weakSelf = self;
    overlay.onOpenInEditor = ^(NSImage *img, NSRect rect, CSTextRecognitionResult * _Nullable result) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        [self openEditorWithImage:img screenRect:rect];
        EditorWindow *editor = self->_editors.lastObject;
        if (editor != nil) {
            if (result != nil) {
                [editor presentPrecomputedOCRResult:result];
            } else {
                [editor openTextRecognizerAutoCopy:NO completion:nil];
            }
        }
    };
    overlay.onClose = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil && self->_quickTextOverlay == overlay) {
                self->_quickTextOverlay = nil;
                [self trimMemoryIfIdle];
            }
        });
    };
    _quickTextOverlay = overlay;
    [overlay startAndPresent];
}

- (void)openEditorWithImage:(NSImage *)image screenRect:(NSRect)rect {
    EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:rect image:image];
    __weak typeof(self) weakSelf = self;
    editor.onNewCapture = ^{ [weakSelf takeScreenshot:nil]; };
    editor.onCopied = ^(NSImage *copied) {
        [weakSelf noticeForImage:copied screenRect:rect copied:YES savedTo:nil];
    };
    editor.onClose = ^(EditorWindow *window) {
        // Letting go of a window while it is still closing can free it under AppKit's feet.
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil) {
                [self->_editors removeObjectIdenticalTo:window];
                [self trimMemoryIfIdle];
            }
        });
    };
    [_editors addObject:editor];
    if (!_testMode) {
        [NSApp activateIgnoringOtherApps:YES];
    }
    [editor makeKeyAndOrderFront:nil];
    [editor orderFrontRegardless];
}

#pragma mark - Video

- (void)startRecording:(NSRect)rect faceCamWindow:(nullable FaceCamBubbleWindow *)faceCamWindow {
    CSRecordingOptions *options = [CSRecordingOptions optionsFromPreferences];
    void (^checkCameraAndStart)(void) = ^{
        if (!options.faceCam || faceCamWindow != nil) {
            [self startRecording:rect options:options faceCamWindow:faceCamWindow];
            return;
        }
        [CSMediaDevices requestCameraAccessIfNeeded:^(BOOL granted) {
            options.faceCam = granted;
            [self startRecording:rect options:options faceCamWindow:nil];
            if (!granted) {
                [CSNotice showMessage:@"Recording without the face cam. Allow Camera in System Settings."];
            }
        }];
    };
    if (!options.microphone) {
        checkCameraAndStart();
        return;
    }
    [VideoRecorder requestMicrophoneAccessIfNeeded:^(BOOL granted) {
        options.microphone = granted;
        if (!granted) {
            [CSNotice showMessage:@"Recording without the microphone. Allow it in System Settings."];
        }
        checkCameraAndStart();
    }];
}

- (void)wireFaceCamCloseHandler:(FaceCamBubbleWindow *)bubble {
    __weak typeof(self) weakSelf = self;
    bubble.onRequestClose = ^{
        [weakSelf toggleLiveFaceCam];
    };
    bubble.onAppearanceChanged = nil;
}

- (void)toggleLiveFaceCam {
    VideoRecorder *recorder = _recorder;
    RecordingControlWindow *bar = _recordingBar;
    if (recorder == nil || bar == nil) {
        return;
    }
    if (_faceCamWindow != nil) {
        [_faceCamWindow dismissAll];
        _faceCamWindow = nil;
        [CSPrefs setBool:NO forKey:CSRecordCameraKey];
        [bar setFaceCamEnabled:NO];
        [recorder updateFaceCamWindowID:kCGNullWindowID];
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^openBubble)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_recorder != recorder) {
            return;
        }
        FaceCamBubbleWindow *bubble = [[FaceCamBubbleWindow alloc] init];
        [bubble setOverlayPresentation:NO];
        [bubble constrainToRect:recorder.screenRect animated:NO];
        [self wireFaceCamCloseHandler:bubble];
        [bubble orderFrontRegardless];
        [bubble startCamera];
        self->_faceCamWindow = bubble;
        [CSPrefs setBool:YES forKey:CSRecordCameraKey];
        [bar setFaceCamEnabled:YES];
        [recorder updateFaceCamWindowID:(CGWindowID)bubble.windowNumber];
    };
    if (_testMode) {
        openBubble();
        return;
    }
    [CSMediaDevices requestCameraAccessIfNeeded:^(BOOL granted) {
        if (granted) {
            openBubble();
        } else {
            [CSNotice showMessage:@"Camera access denied. Allow Choxieshoot in System Settings."];
        }
    }];
}

- (void)startRecording:(NSRect)rect options:(CSRecordingOptions *)options faceCamWindow:(nullable FaceCamBubbleWindow *)faceCamWindow {
    if (_recorder != nil) {
        [faceCamWindow dismissAll];
        return;
    }
    if (options.faceCam) {
        FaceCamBubbleWindow *bubble = faceCamWindow ?: [[FaceCamBubbleWindow alloc] init];
        [bubble setOverlayPresentation:NO];
        [bubble constrainToRect:rect animated:YES];
        [self wireFaceCamCloseHandler:bubble];
        [bubble orderFrontRegardless];
        [bubble startCamera];
        _faceCamWindow = bubble;
        options.faceCamWindowID = (CGWindowID)bubble.windowNumber;
    } else if (faceCamWindow != nil) {
        [faceCamWindow dismissAll];
    }

    VideoRecorder *recorder = [[VideoRecorder alloc] initWithScreenRect:rect options:options];
    RecordingControlWindow *bar = [[RecordingControlWindow alloc] initWithRecordedScreenRect:rect
                                                                                  microphone:options.microphone
                                                                                 systemAudio:options.systemAudio];
    [bar setFaceCamEnabled:(_faceCamWindow != nil)];
    _recorder = recorder;
    _recordingBar = bar;
    __weak typeof(self) weakSelf = self;
    __weak VideoRecorder *weakRecorder = recorder;
    __weak RecordingControlWindow *weakBar = bar;
    recorder.onInterrupted = ^{ [weakSelf stopRecording:nil]; };
    bar.onStop = ^{ [weakSelf stopRecording:nil]; };
    bar.onCancel = ^{ [weakSelf discardRecording]; };
    bar.onTick = ^(NSString *clock) { [weakSelf showClock:clock]; };
    bar.onToggleFaceCam = ^{ [weakSelf toggleLiveFaceCam]; };
    bar.onPauseResume = ^{
        BOOL pause = !weakRecorder.isPaused;
        pause ? [weakRecorder pauseRecording] : [weakRecorder resumeRecording];
        [weakBar setPaused:pause];
    };
    [self updateStatusItem];
    [bar countDownFrom:[CSPrefs integerForKey:CSVideoCountdownKey] completion:^{
        NSError *error = nil;
        if ([weakRecorder startRecordingWithError:&error]) {
            return;
        }
        [weakSelf discardRecording];
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Recording could not start";
        alert.informativeText = error.localizedDescription ?: @"macOS did not give a reason.";
        [NSApp activateIgnoringOtherApps:YES];
        [alert runModal];
    }];
}

- (void)showClock:(NSString *)clock { _statusItem.button.title = [@" " stringByAppendingString:clock]; }

- (nullable VideoRecorder *)endRecordingInterface {
    VideoRecorder *recorder = _recorder;
    _recorder = nil;
    [_recordingBar dismissAllOverlays];
    _recordingBar = nil;
    [_quickTextOverlay dismiss];
    _quickTextOverlay = nil;
    [_faceCamWindow dismissAll];
    _faceCamWindow = nil;
    [self updateStatusItem];
    return recorder;
}

- (void)discardRecording { [[self endRecordingInterface] cancelRecording]; }

- (void)stopRecording:(nullable id)sender {
    if (_faceCamRecorder != nil) {
        [self stopFaceCamFullScreen];
        return;
    }
    VideoRecorder *recorder = [self endRecordingInterface];
    if (!recorder.isRecording) {
        return;  // Stopped during the countdown.
    }
    NSRect rect = recorder.screenRect;
    [recorder stopRecordingWithCompletion:^(NSURL *url, NSError *error) {
        if (url == nil) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"The recording could not be finished";
            alert.informativeText = error.localizedDescription ?: @"macOS did not give a reason.";
            [NSApp activateIgnoringOtherApps:YES];
            [alert runModal];
            return;
        }
        [self openVideoEditorWithURL:url screenRect:rect].isUnsavedRecording = YES;
    }];
}

#pragma mark - Full-Frame Face Cam Recorder (Creator)

- (BOOL)preferencesIsFullFrameFaceCamRecording {
    return _faceCamRecorder != nil || _faceCamCountdownTimer != nil;
}

- (void)preferencesToggleFullFrameFaceCam {
    [self recordFaceCamFullScreen:nil];
}

- (void)openCreatorSettings:(nullable id)sender {
    [self showPreferences:nil];
    [_preferences showTab:3];
}

- (void)recordFaceCamFullScreen:(nullable id)sender {
    if (_faceCamRecorder != nil || _faceCamCountdownTimer != nil) {
        [self stopFaceCamFullScreen];
        return;
    }
    if (_recorder != nil) {
        [CSNotice showMessage:@"Stop screen recording before starting Face Cam recording."];
        return;
    }
    [_launcher close];
    CSFaceCamRecordingOptions *options = [CSFaceCamRecordingOptions optionsFromPreferences];
    __weak typeof(self) weakSelf = self;
    void (^checkMicAndStart)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) { return; }
        if (!options.microphone || self->_testMode) {
            [self beginFaceCamRecordingWithOptions:options];
            return;
        }
        [VideoRecorder requestMicrophoneAccessIfNeeded:^(BOOL granted) {
            options.microphone = granted;
            if (!granted) {
                [CSNotice showMessage:@"Recording face cam without microphone. Allow it in System Settings."];
            }
            [self beginFaceCamRecordingWithOptions:options];
        }];
    };

    if (_testMode) {
        checkMicAndStart();
        return;
    }
    [CSMediaDevices requestCameraAccessIfNeeded:^(BOOL granted) {
        if (!granted) {
            [CSNotice showMessage:@"Camera access denied. Allow Choxieshoot in System Settings."];
            return;
        }
        checkMicAndStart();
    }];
}

- (void)beginFaceCamRecordingWithOptions:(CSFaceCamRecordingOptions *)options {
    if (_faceCamRecorder != nil || _faceCamCountdownTimer != nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^startNow)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self->_faceCamRecorder != nil) { return; }
        FaceCamRecorder *recorder = [[FaceCamRecorder alloc] initWithOptions:options];
        recorder.onTick = ^(NSString *clock) { [weakSelf showClock:clock]; };
        recorder.onInterrupted = ^{ [weakSelf stopFaceCamFullScreen]; };
        recorder.onRequestStop = ^{ [weakSelf stopFaceCamFullScreen]; };
        NSError *error = nil;
        if (![recorder startRecordingWithError:&error]) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"Face cam recording could not start";
            alert.informativeText = error.localizedDescription ?: @"macOS did not give a reason.";
            [NSApp activateIgnoringOtherApps:YES];
            [alert runModal];
            return;
        }
        self->_faceCamRecorder = recorder;
        [self updateStatusItem];
        if (!options.showPreview) {
            [CSNotice showMessage:@"Recording full-frame face cam in background"];
        }
    };

    NSInteger countdown = _testMode ? 0 : [CSPrefs integerForKey:CSVideoCountdownKey];
    if (countdown <= 0) {
        startNow();
        return;
    }
    __block NSInteger remaining = countdown;
    [CSNotice showMessage:[NSString stringWithFormat:@"Face cam in %ld", (long)remaining]];
    _faceCamCountdownTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            [timer invalidate];
            return;
        }
        remaining--;
        if (remaining > 0) {
            [CSNotice showMessage:[NSString stringWithFormat:@"Face cam in %ld", (long)remaining]];
        } else {
            [timer invalidate];
            self->_faceCamCountdownTimer = nil;
            [CSNotice dismiss];
            startNow();
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:_faceCamCountdownTimer forMode:NSRunLoopCommonModes];
}

- (void)stopFaceCamFullScreen {
    if (_faceCamCountdownTimer != nil) {
        [_faceCamCountdownTimer invalidate];
        _faceCamCountdownTimer = nil;
        [CSNotice dismiss];
        return;
    }
    FaceCamRecorder *recorder = _faceCamRecorder;
    if (recorder == nil) {
        return;
    }
    _faceCamRecorder = nil;
    [self updateStatusItem];
    if (!recorder.isRecording) {
        return;
    }
    NSRect visible = [self mouseScreen].visibleFrame;
    [recorder stopRecordingWithCompletion:^(NSURL *url, NSError *error) {
        if (url == nil) {
            if (error != nil) {
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"The face cam recording could not be finished";
                alert.informativeText = error.localizedDescription ?: @"macOS did not give a reason.";
                [NSApp activateIgnoringOtherApps:YES];
                [alert runModal];
            }
            return;
        }
        [self openVideoEditorWithURL:url screenRect:visible].isUnsavedRecording = YES;
    }];
}

- (VideoPreviewWindow *)openVideoEditorWithURL:(NSURL *)url screenRect:(NSRect)screenRect {
    VideoPreviewWindow *window = [[VideoPreviewWindow alloc] initWithScreenRect:screenRect videoURL:url];
    __weak typeof(self) weakSelf = self;
    window.onNewRecording = ^{ [weakSelf recordVideo:nil]; };
    window.onClose = ^(VideoPreviewWindow *closed) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil) {
                [self->_videoEditors removeObjectIdenticalTo:closed];
                [self trimMemoryIfIdle];
            }
        });
    };
    [_videoEditors addObject:window];
    if (!_testMode) {
        [NSApp activateIgnoringOtherApps:YES];
    }
    [window makeKeyAndOrderFront:nil];
    return window;
}

- (void)openVideo:(nullable id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[@"mp4", @"mov", @"m4v"];
    if ([panel runModal] == NSModalResponseOK && panel.URL != nil) {
        [_launcher close];
        [self openVideoEditorWithURL:panel.URL screenRect:[self mouseScreen].visibleFrame];
    }
}

#pragma mark - Launcher and settings

- (void)bringForward:(NSWindow *)window {
    if (!window.isVisible) {
        NSRect visible = [self mouseScreen].visibleFrame;
        [window setFrameOrigin:NSMakePoint(floor(NSMidX(visible) - NSWidth(window.frame) / 2.0),
                                           floor(NSMidY(visible) - NSHeight(window.frame) / 2.0))];
    }
    [window deminiaturize:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
}

- (void)showLauncher:(nullable id)sender {
    if (_launcher == nil) {
        _launcher = [[LauncherWindow alloc] initWithTarget:self delaySeconds:[self delaySeconds]];
        __weak typeof(self) weakSelf = self;
        _launcher.onClose = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self != nil && !self->_launcher.isVisible) {
                    self->_launcher = nil;
                    [self trimMemoryIfIdle];
                }
            });
        };
    }
    [_launcher setPermissionGranted:[ScreenPermission isGranted]];
    [self bringForward:_launcher];
}

- (void)toggleClipboardHistory:(nullable id)sender {
    if (_clipboardWindow != nil && _clipboardWindow.isVisible) {
        [_clipboardWindow close];
        return;
    }
    if (_clipboardWindow == nil) {
        _clipboardWindow = [[ClipboardHistoryWindow alloc] init];
        __weak typeof(self) weakSelf = self;
        _clipboardWindow.onClose = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self != nil && !self->_clipboardWindow.isVisible) {
                    self->_clipboardWindow = nil;
                    [self trimMemoryIfIdle];
                }
            });
        };
        _clipboardWindow.onOpenSettings = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self != nil) {
                [self showPreferences:nil];
                [self->_preferences showTab:4];
            }
        };
        _clipboardWindow.onOpenImageInEditor = ^(NSImage *image, NSString *title) {
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) return;
            NSRect visible = [self mouseScreen].visibleFrame;
            NSRect rect = NSMakeRect(floor(NSMidX(visible) - MIN(image.size.width, NSWidth(visible) * 0.7) / 2.0),
                                     floor(NSMidY(visible) - MIN(image.size.height, NSHeight(visible) * 0.7) / 2.0),
                                     image.size.width, image.size.height);
            [self openEditorWithImage:image screenRect:rect];
        };
        _clipboardWindow.onOpenVideoInEditor = ^(NSURL *videoURL) {
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) return;
            [self openVideoEditorWithURL:videoURL screenRect:[self mouseScreen].visibleFrame];
        };
        _clipboardWindow.onCopiedItem = ^{
            [CSNotice showMessage:@"Copied"];
        };
    }
    [_clipboardWindow showNearCursor];
}

- (void)showPreferences:(nullable id)sender {
    if (_preferences == nil) {
        _preferences = [[PreferencesWindow alloc] initWithDelegate:self];
        __weak typeof(self) weakSelf = self;
        _preferences.onClose = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self != nil && !self->_preferences.isVisible) {
                    self->_preferences = nil;
                    [self trimMemoryIfIdle];
                }
            });
        };
    }
    [self bringForward:_preferences];
}

- (void)grantPermission:(nullable id)sender {
    [ScreenPermission invalidate];
    if (![ScreenPermission isGranted]) {
        [ScreenPermission resetEntry];
    }
    [ScreenPermission request];
}

- (void)resetPermission:(nullable id)sender {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Reset Screen Recording access?";
    alert.informativeText = @"Use this when the switch in System Settings is on but captures still do not work. Choxieshoot restarts and asks again.";
    [alert addButtonWithTitle:@"Reset and Restart"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        [ScreenPermission resetEntry];
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"CSAutoRequestOnLaunch"];
        [self relaunch:nil];
    }
}

- (void)relaunch:(nullable id)sender {
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.createsNewApplicationInstance = YES;
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:NSBundle.mainBundle.bundleURL configuration:configuration
                                      completionHandler:^(NSRunningApplication *app, NSError *error) {
        if (error == nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ [NSApp terminate:nil]; });
        }
    }];
}

#pragma mark - PreferencesWindowDelegate

- (BOOL)preferencesSetShortcut:(nullable CSShortcut *)shortcut forAction:(CSHotKeyAction)action error:(NSString **)message {
    for (NSInteger other = 0; other < CSHotKeyActionCount; other++) {
        CSShortcut *taken = [CSShortcut shortcutForAction:(CSHotKeyAction)other];
        if (other != action && shortcut != nil && taken.keyCode == shortcut.keyCode && taken.carbonModifiers == shortcut.carbonModifiers && taken != nil) {
            *message = [NSString stringWithFormat:@"%@ is already used for “%@”.", [shortcut displayString], [CSShortcut titleForAction:(CSHotKeyAction)other]];
            return NO;
        }
    }
    if (![self registerShortcut:shortcut forAction:action]) {
        *message = [NSString stringWithFormat:@"%@ is taken by macOS or another app.", [shortcut displayString]];
        [self registerShortcut:[CSShortcut shortcutForAction:action] forAction:action];
        return NO;
    }
    [CSShortcut setShortcut:shortcut forAction:action];
    return YES;
}

- (void)preferencesChanged {
    [self updateStatusItem];
    [self updateDockFallback];
    [self applyActivationPolicy];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf updateDockFallback];
    });
    // Changing the Dock setting makes macOS drop focus, so take it back for the window being used.
    [NSApp activateIgnoringOtherApps:YES];
    [_preferences makeKeyAndOrderFront:nil];
}

- (void)preferencesAppearanceChanged {
    [CSTheme applyAppearancePreference];
    [_launcher close];
    PreferencesWindow *old = _preferences;
    NSPoint origin = old.frame.origin;
    _preferences = nil;
    [self showPreferences:nil];
    [_preferences setFrameOrigin:origin];
    old.onClose = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ [old close]; });
}

- (void)preferencesClipboardSettingsChanged {
    [[CSClipboardHistory sharedHistory] applySettings];
    if (_clipboardWindow != nil && _clipboardWindow.isVisible) {
        [_clipboardWindow reloadItems];
    }
}

@end
