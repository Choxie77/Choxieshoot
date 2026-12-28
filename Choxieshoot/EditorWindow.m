#import "EditorWindow.h"
#import "CanvasView.h"
#import "ToolbarView.h"
#import "TextRecognizer.h"
#import "CSTheme.h"
#import "ColorInspectorView.h"
#import "TextOptionsView.h"
#import "TextRecognizerView.h"
#import "ChoxieshootPreferences.h"
#import "CSControls.h"
#import "CSImageOutput.h"
#import "CSHoverTooltip.h"
#import "CSStudioServer.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <malloc/malloc.h>

static const CGFloat kCanvasGap = 8.0;
static const CGFloat kHeaderHeight = 38.0;
static const CGFloat kMinContentWidth = 720.0;

@interface CSPopupPanel : NSPanel
@property (nonatomic, copy, nullable) void (^onEscape)(void);
@end

@implementation CSPopupPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
- (void)cancelOperation:(id)sender {
    if (self.onEscape) {
        self.onEscape();
    }
}
@end

@interface EditorWindow () <CanvasViewDelegate, ToolbarViewDelegate, TextRecognizerViewDelegate, NSWindowDelegate>

@property (nonatomic, strong) NSView *headerBar;
@property (nonatomic, strong) NSTextField *headerTitleLabel;
@property (nonatomic, strong) NSTextField *headerSizeLabel;
@property (nonatomic, strong) NSView *headerBorder;
@property (nonatomic, strong) NSButton *headerLibraryButton;
@property (nonatomic, strong) NSButton *headerPinButton;
@property (nonatomic) BOOL savedToLibrary;
@property (nonatomic, strong) CanvasView *canvasView;
@property (nonatomic, strong) ToolbarView *toolbarView;
@property (nonatomic, strong, nullable) CSPopupPanel *popupPanel;
@property (nonatomic, weak, nullable) NSView *activePopupView;
@property (nonatomic) NSSize activePopupSize;
@property (nonatomic, strong, nullable) ColorInspectorView *colorInspector;
@property (nonatomic, strong, nullable) TextOptionsView *textOptions;
@property (nonatomic, strong, nullable) TextRecognizerView *textRecognizerView;
@property (nonatomic, strong, nullable) CSTextRecognitionResult *ocrResult;
@property (nonatomic, strong, nullable) NSImage *screenshot;
@property (nonatomic) CGFloat toolbarHeight;
@property (nonatomic) BOOL ocrInProgress;
@property (nonatomic) NSUInteger ocrGeneration;
@property (nonatomic) BOOL hasAnimatedIn;
@property (nonatomic) BOOL didCleanUp;

@end

@implementation EditorWindow

- (instancetype)initWithScreenRect:(NSRect)screenRect image:(NSImage *)image {
    self.screenshot = image;

    NSSize imageSize = image.size;
    NSScreen *targetScreen = [self screenContainingRect:screenRect];
    NSRect visible = targetScreen != nil ? targetScreen.visibleFrame : [NSScreen mainScreen].visibleFrame;

    CGFloat maxCanvasWidth = MAX(visible.size.width - 40.0, 200.0);
    CGFloat maxCanvasHeight = MAX(visible.size.height - 196.0, 120.0);
    CGFloat scale = 1.0;
    if (imageSize.width > 0) {
        scale = MIN(scale, maxCanvasWidth / imageSize.width);
    }
    if (imageSize.height > 0) {
        scale = MIN(scale, maxCanvasHeight / imageSize.height);
    }
    scale = MAX(scale, 0.05);

    NSSize displaySize = NSMakeSize(floor(imageSize.width * scale), floor(imageSize.height * scale));
    CGFloat minimumWidth = MIN(kMinContentWidth, MAX(visible.size.width - 20.0, 360.0));
    CGFloat contentWidth = MAX(displaySize.width, minimumWidth);
    CGFloat toolbarHeight = [ToolbarView preferredHeightForWidth:contentWidth];
    CGFloat contentHeight = displaySize.height + toolbarHeight + kCanvasGap + kHeaderHeight;

    CGFloat imageInset = (contentWidth - displaySize.width) / 2.0;
    CGFloat originX = screenRect.origin.x - imageInset;
    CGFloat originY = screenRect.origin.y - toolbarHeight - kCanvasGap;
    originX = MIN(MAX(originX, NSMinX(visible)), NSMaxX(visible) - contentWidth);
    originY = MIN(MAX(originY, NSMinY(visible)), NSMaxY(visible) - contentHeight);

    self = [super initWithContentRect:NSMakeRect(originX, originY, contentWidth, contentHeight)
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

    self.title = @"Choxieshoot Screenshot";
    self.miniwindowTitle = @"Screenshot";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.floatingPanel = NO;
    self.becomesKeyOnlyIfNeeded = NO;
    self.worksWhenModal = YES;
    self.hidesOnDeactivate = NO;
    self.toolbarHeight = toolbarHeight;
    self.releasedWhenClosed = NO;
    self.opaque = YES;
    self.backgroundColor = [CSTheme surface];
    self.hasShadow = YES;
    self.level = NSNormalWindowLevel;
    self.movableByWindowBackground = YES;
    self.collectionBehavior = NSWindowCollectionBehaviorDefault;
    self.delegate = self;
    self.acceptsMouseMovedEvents = YES;
    [self enableTrafficLightMinimizeButton];

    NSView *container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, contentWidth, contentHeight)];
    container.wantsLayer = YES;
    container.layer.backgroundColor = [CSTheme canvasBackdrop].CGColor;
    self.contentView = container;

    self.headerBar = [[NSView alloc] initWithFrame:NSMakeRect(0, contentHeight - kHeaderHeight, contentWidth, kHeaderHeight)];
    self.headerBar.wantsLayer = YES;
    self.headerBar.layer.backgroundColor = [CSTheme controlSurface].CGColor;
    [container addSubview:self.headerBar];

    self.headerBorder = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, contentWidth, 1.0)];
    self.headerBorder.wantsLayer = YES;
    self.headerBorder.layer.backgroundColor = [CSTheme border].CGColor;
    [self.headerBar addSubview:self.headerBorder];

    self.headerTitleLabel = [NSTextField labelWithString:@"Screenshot"];
    self.headerTitleLabel.font = [NSFont systemFontOfSize:12.0 weight:NSFontWeightSemibold];
    self.headerTitleLabel.textColor = [CSTheme text];
    [self.headerBar addSubview:self.headerTitleLabel];

    self.headerSizeLabel = [NSTextField labelWithString:[NSString stringWithFormat:@"%ld × %ld",
                                                         (long)lround(displaySize.width),
                                                         (long)lround(displaySize.height)]];
    self.headerSizeLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.0 weight:NSFontWeightMedium];
    self.headerSizeLabel.textColor = [CSTheme mutedText];
    [self.headerBar addSubview:self.headerSizeLabel];

    self.headerLibraryButton = [self headerButtonWithTitle:@"Save to Library"
                                                    symbol:@"bookmark"
                                                   tooltip:@"Save to Library (⌘L)"
                                                    action:@selector(saveToLibrary:)];
    [self.headerBar addSubview:self.headerLibraryButton];

    self.headerPinButton = [self headerButtonWithTitle:@"Pin"
                                                symbol:@"pin"
                                               tooltip:@"Keep Window on Top"
                                                action:@selector(headerPinClicked:)];
    [self.headerBar addSubview:self.headerPinButton];

    [self layoutHeaderBarForWidth:contentWidth displaySize:displaySize];

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:self.headerLibraryButton
                 title:@"Save to Library"
              shortcut:@"⌘L"
           explanation:@"Saves this screenshot to your Choxieshoot Library without opening the browser."];
    [tips registerView:self.headerPinButton
                 title:@"Pin on Top"
              shortcut:nil
           explanation:@"Keep this screenshot floating above other windows so you can reference it while typing."];
    self.canvasView = [[CanvasView alloc] initWithFrame:NSMakeRect(imageInset,
                                                                   toolbarHeight + kCanvasGap,
                                                                   displaySize.width,
                                                                   displaySize.height)];
    self.canvasView.backgroundImage = image;
    self.canvasView.delegate = self;
    self.canvasView.wantsLayer = YES;
    self.canvasView.layer.borderWidth = 1.0;
    self.canvasView.layer.borderColor = [CSTheme border].CGColor;
    [container addSubview:self.canvasView];

    self.toolbarView = [[ToolbarView alloc] initWithFrame:NSMakeRect(0, 0, contentWidth, toolbarHeight)];
    self.toolbarView.delegate = self;
    [container addSubview:self.toolbarView];

    [self makeFirstResponder:self.canvasView];
    _pinnedOnTop = [CSPrefs boolForKey:CSKeepOnTopKey];
    [self applyPin];
    return self;
}

- (CSPopupPanel *)ensurePopupPanel {
    if (_popupPanel == nil) {
        _popupPanel = [[CSPopupPanel alloc] initWithContentRect:NSMakeRect(0, 0, 240, 150)
                                                      styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                        backing:NSBackingStoreBuffered
                                                          defer:NO];
        _popupPanel.floatingPanel = NO;
        _popupPanel.becomesKeyOnlyIfNeeded = YES;
        _popupPanel.worksWhenModal = YES;
        _popupPanel.hidesOnDeactivate = NO;
        _popupPanel.releasedWhenClosed = NO;
        _popupPanel.opaque = NO;
        _popupPanel.backgroundColor = [NSColor clearColor];
        _popupPanel.hasShadow = YES;
        _popupPanel.level = self.level;
        NSView *holder = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 240, 150)];
        holder.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _popupPanel.contentView = holder;
        __weak typeof(self) weakSelf = self;
        _popupPanel.onEscape = ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil) return;
            if (strongSelf.canvasView.ocrMode) {
                [strongSelf closeTextRecognizer];
            } else {
                [strongSelf hidePopupPanel];
            }
        };
    }
    return _popupPanel;
}

- (void)repositionPopupPanelForSize:(NSSize)size {
    if (_popupPanel == nil) {
        return;
    }
    NSRect edFrame = self.frame;
    NSScreen *scr = [self screenContainingRect:edFrame];
    NSRect vis = scr != nil ? scr.visibleFrame : [NSScreen mainScreen].visibleFrame;
    CGFloat gap = 10.0;
    CGFloat x = 0.0;
    CGFloat y = 0.0;

    CGFloat topAlignedY = MIN(MAX(NSMaxY(edFrame) - size.height, NSMinY(vis) + 6.0),
                              NSMaxY(vis) - size.height - 6.0);
    CGFloat centerAlignedX = MIN(MAX(floor(NSMidX(edFrame) - size.width * 0.5), NSMinX(vis) + 6.0),
                                 NSMaxX(vis) - size.width - 6.0);

    if (NSMaxX(edFrame) + gap + size.width <= NSMaxX(vis) - 4.0) {
        // Preferred: Dock outside right edge of editor
        x = NSMaxX(edFrame) + gap;
        y = topAlignedY;
    } else if (NSMinX(edFrame) - gap - size.width >= NSMinX(vis) + 4.0) {
        // Second choice: Dock outside left edge of editor
        x = NSMinX(edFrame) - gap - size.width;
        y = topAlignedY;
    } else if (NSMinY(edFrame) - gap - size.height >= NSMinY(vis) + 4.0) {
        // Third choice: Dock below editor
        x = centerAlignedX;
        y = NSMinY(edFrame) - gap - size.height;
    } else if (NSMaxY(edFrame) + gap + size.height <= NSMaxY(vis) - 4.0) {
        // Fourth choice: Dock above editor
        x = centerAlignedX;
        y = NSMaxY(edFrame) + gap;
    } else {
        // Full-screen editor fallback: inside top-right corner below header
        x = MAX(NSMinX(vis) + 8.0, NSMaxX(edFrame) - size.width - 12.0);
        y = MAX(NSMinY(vis) + 8.0, NSMaxY(edFrame) - kHeaderHeight - size.height - 12.0);
    }

    [_popupPanel setFrame:NSMakeRect(round(x), round(y), size.width, size.height) display:YES];
}

- (void)showPopupView:(NSView *)popupView preferredSize:(NSSize)size {
    CSPopupPanel *panel = [self ensurePopupPanel];
    if (self.activePopupView != nil && self.activePopupView != popupView) {
        self.activePopupView.hidden = YES;
        [self.activePopupView removeFromSuperview];
    }
    popupView.hidden = NO;
    popupView.frame = NSMakeRect(0, 0, size.width, size.height);
    if (popupView.superview != panel.contentView) {
        [panel.contentView addSubview:popupView];
    }
    self.activePopupView = popupView;
    self.activePopupSize = size;
    panel.level = self.level;
    [self repositionPopupPanelForSize:size];
    if (panel.parentWindow != self) {
        [self addChildWindow:panel ordered:NSWindowAbove];
    }
    [panel orderFront:nil];
}

- (void)hidePopupPanel {
    _colorInspector.hidden = YES;
    _textOptions.hidden = YES;
    _textRecognizerView.hidden = YES;
    if (self.activePopupView != nil) {
        [self.activePopupView removeFromSuperview];
        self.activePopupView = nil;
    }
    self.activePopupSize = NSZeroSize;
    if (_popupPanel != nil) {
        if (_popupPanel.parentWindow == self) {
            [self removeChildWindow:_popupPanel];
        }
        [_popupPanel orderOut:nil];
    }
}

- (ColorInspectorView *)ensureColorInspector {
    if (_colorInspector == nil) {
        _colorInspector = [[ColorInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 240.0, 150.0)];
        _colorInspector.hidden = YES;
        __weak typeof(self) weakSelf = self;
        _colorInspector.onToggleLock = ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }
            BOOL nextLocked = !strongSelf->_colorInspector.isLocked;
            if (nextLocked && strongSelf->_colorInspector.currentColor == nil) {
                return;
            }
            strongSelf.canvasView.colorPickerLocked = nextLocked;
            [strongSelf->_colorInspector setLocked:nextLocked animated:YES];
        };
    }
    return _colorInspector;
}

- (TextOptionsView *)ensureTextOptions {
    if (_textOptions == nil) {
        _textOptions = [[TextOptionsView alloc] initWithFrame:NSMakeRect(0, 0, 232.0, 138.0)];
        _textOptions.hidden = YES;
        __weak typeof(self) weakSelf = self;
        _textOptions.onChange = ^(CGFloat fontSize, BOOL bold, BOOL background) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.textFontSize = fontSize;
            strongSelf.canvasView.textBold = bold;
            strongSelf.canvasView.textBackground = background;
            [strongSelf.canvasView applyTextStyleToActiveEditor];
        };
        _textOptions.onSpotlightChange = ^(CSSpotlightShape shape, CGFloat dimOpacity, BOOL feather) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.spotlightShape = shape;
            strongSelf.canvasView.spotlightDimOpacity = dimOpacity;
            strongSelf.canvasView.spotlightFeather = feather;
        };
        _textOptions.onRedactChange = ^(CSRedactMode mode) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.redactMode = mode;
        };
        _textOptions.onArrowChange = ^(BOOL curved) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.arrowCurved = curved;
        };
        _textOptions.onRectChange = ^(BOOL rounded) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.shapeRounded = rounded;
        };
        _textOptions.onCalloutChange = ^(BOOL speechBubble) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.calloutSpeechBubble = speechBubble;
        };
        _textOptions.onLoupeChange = ^(CGFloat magnification) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            strongSelf.canvasView.loupeMagnification = magnification;
        };
        _textOptions.onRequestClose = ^{
            [weakSelf hidePopupPanel];
        };
    }
    return _textOptions;
}

- (TextRecognizerView *)ensureTextRecognizerView {
    if (_textRecognizerView == nil) {
        _textRecognizerView = [[TextRecognizerView alloc] initWithFrame:NSMakeRect(0, 0, 320.0, 236.0)];
        _textRecognizerView.delegate = self;
        _textRecognizerView.hidden = YES;
    }
    return _textRecognizerView;
}

- (NSButton *)headerButtonWithTitle:(NSString *)title
                             symbol:(NSString *)symbolName
                            tooltip:(NSString *)tooltip
                             action:(SEL)action {
    NSButton *btn = [[NSButton alloc] initWithFrame:NSZeroRect];
    btn.bordered = NO;
    btn.bezelStyle = NSBezelStyleInline;
    btn.wantsLayer = YES;
    btn.layer.cornerRadius = CSRadiusSmall;
    btn.toolTip = tooltip;
    [btn setAccessibilityLabel:title];
    btn.target = self;
    btn.action = action;
    NSImage *img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:title];
    if (img != nil) {
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:12.0
                                                                                          weight:NSFontWeightMedium];
        btn.image = [img imageWithSymbolConfiguration:cfg] ?: img;
        btn.imagePosition = NSImageOnly;
    } else {
        btn.title = title;
    }
    btn.contentTintColor = [CSTheme mutedText];
    return btn;
}

- (void)layoutHeaderBarForWidth:(CGFloat)contentWidth displaySize:(NSSize)displaySize {
    self.headerBorder.frame = NSMakeRect(0.0, 0.0, contentWidth, 1.0);
    CGFloat midY = kHeaderHeight / 2.0;
    self.headerTitleLabel.frame = NSMakeRect(80.0, floor(midY - 8.5), 76.0, 17.0);
    CGImageRef pixels = [self.screenshot CGImageForProposedRect:NULL context:nil hints:nil];
    self.headerSizeLabel.stringValue = pixels != NULL
        ? [NSString stringWithFormat:@"%zu × %zu", CGImageGetWidth(pixels), CGImageGetHeight(pixels)] : @"";
    CGFloat rightX = contentWidth - 12.0;
    self.headerPinButton.frame = NSMakeRect(rightX - 24.0, floor(midY - 12.0), 24.0, 24.0);
    self.headerLibraryButton.frame = NSMakeRect(rightX - 54.0, floor(midY - 12.0), 24.0, 24.0);
    self.headerSizeLabel.frame = NSMakeRect(160.0, floor(midY - 8.0), MAX(60.0, NSMinX(self.headerLibraryButton.frame) - 172.0), 16.0);
}

- (void)saveToLibrary:(nullable id)sender {
    [self.canvasView commitTextEditorIfNeeded];
    NSImage *image = [self.canvasView renderCompositeImage];
    if (image == nil) {
        [self showToast:@"Could not render screenshot" duration:2.0];
        return;
    }
    NSError *error = nil;
    NSString *title = self.title.length > 0 && ![self.title isEqualToString:@"Choxieshoot Screenshot"]
        ? self.title
        : @"Screenshot";
    NSString *sessionID = [[CSStudioServer sharedServer] savePhotoToLibrary:image title:title pinned:YES error:&error];
    if (sessionID == nil) {
        [self showError:error.localizedDescription ?: @"Could not save to Library."];
        return;
    }
    self.savedToLibrary = YES;
    self.headerLibraryButton.image = [CSTheme symbol:@"bookmark.fill" size:12.0 weight:NSFontWeightMedium];
    self.headerLibraryButton.contentTintColor = [CSTheme accent];
    self.headerLibraryButton.layer.backgroundColor = [CSTheme selectedToolBackground].CGColor;
    [self showToast:@"Saved to Library" duration:1.8];
}

- (void)openInBrowserStudio:(nullable id)sender {
    [self.canvasView commitTextEditorIfNeeded];
    NSImage *image = [self.canvasView renderCompositeImage];
    if (image == nil) {
        [self showToast:@"Could not render screenshot" duration:2.0];
        return;
    }
    NSError *error = nil;
    NSURL *url = [[CSStudioServer sharedServer] createPhotoSessionWithImage:image title:@"Screenshot" error:&error];
    if (url == nil) {
        [self showError:error.localizedDescription ?: @"Could not start Browser Studio."];
        return;
    }
    if (getenv("CS_TEST_MODE") == NULL) {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
    [self showToast:@"Opened in Browser Studio" duration:2.0];
}

- (void)headerPinClicked:(id)sender {
    [self setPinnedOnTop:!self.pinnedOnTop];
}

- (void)enableTrafficLightMinimizeButton {
    NSButton *miniBtn = [self standardWindowButton:NSWindowMiniaturizeButton];
    if (miniBtn != nil) {
        miniBtn.enabled = YES;
        miniBtn.target = self;
        miniBtn.action = @selector(minimizeWindow:);
    }
}

- (void)orderFrontRegardless {
    [super orderFrontRegardless];
    [self enableTrafficLightMinimizeButton];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [self enableTrafficLightMinimizeButton];
}

- (void)setPinnedOnTop:(BOOL)pinnedOnTop {
    _pinnedOnTop = pinnedOnTop;
    [self applyPin];
    [self showToast:pinnedOnTop ? @"Stays above other windows" : @"Behaves like a normal window" duration:1.5];
}

- (void)applyPin {
    self.floatingPanel = self.pinnedOnTop;
    self.level = self.pinnedOnTop ? NSFloatingWindowLevel : NSNormalWindowLevel;
    self.collectionBehavior = self.pinnedOnTop
        ? (NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary)
        : (NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary);
    if (_popupPanel != nil) {
        _popupPanel.level = self.level;
    }
    [self enableTrafficLightMinimizeButton];
    self.headerPinButton.image = [CSTheme symbol:self.pinnedOnTop ? @"pin.fill" : @"pin" size:12.0 weight:NSFontWeightMedium];
    self.headerPinButton.contentTintColor = self.pinnedOnTop ? [CSTheme accent] : [CSTheme mutedText];
    self.headerPinButton.layer.backgroundColor = (self.pinnedOnTop ? [CSTheme selectedToolBackground] : [NSColor clearColor]).CGColor;
}

- (void)minimizeWindow:(nullable id)sender {
    [self.canvasView commitTextEditorIfNeeded];
    if (self.miniwindowImage == nil && self.screenshot != nil) {
        NSSize src = self.screenshot.size;
        CGFloat scale = MIN(128.0 / MAX(src.width, 1.0), 128.0 / MAX(src.height, 1.0));
        NSSize thumbSize = NSMakeSize(MAX(16.0, round(src.width * scale)), MAX(16.0, round(src.height * scale)));
        NSImage *thumb = [[NSImage alloc] initWithSize:thumbSize];
        [thumb lockFocus];
        [self.screenshot drawInRect:NSMakeRect(0, 0, thumbSize.width, thumbSize.height)
                           fromRect:NSZeroRect
                          operation:NSCompositingOperationCopy
                           fraction:1.0];
        [thumb unlockFocus];
        self.miniwindowImage = thumb;
    }
    if (_popupPanel != nil && _popupPanel.isVisible) {
        if (_popupPanel.parentWindow == self) {
            [self removeChildWindow:_popupPanel];
        }
        [_popupPanel orderOut:nil];
    }
    self.floatingPanel = NO;
    self.level = NSNormalWindowLevel;
    self.collectionBehavior = NSWindowCollectionBehaviorDefault;
    [super miniaturize:sender];
}

- (void)windowDidDeminiaturize:(NSNotification *)notification {
    self.miniwindowImage = nil;
    [self applyPin];
    if (self.activePopupView != nil && !NSEqualSizes(self.activePopupSize, NSZeroSize)) {
        [self showPopupView:self.activePopupView preferredSize:self.activePopupSize];
    }
}

- (void)performMiniaturize:(nullable id)sender {
    [self minimizeWindow:sender];
}

- (void)miniaturize:(nullable id)sender {
    [self minimizeWindow:sender];
}

- (void)makeKeyAndOrderFront:(id)sender {
    [super makeKeyAndOrderFront:sender];
    [self enableTrafficLightMinimizeButton];
    if (!self.hasAnimatedIn) {
        self.hasAnimatedIn = YES;
        self.alphaValue = 1.0;
    }
}

- (NSScreen *)screenContainingRect:(NSRect)rect {
    NSPoint center = NSMakePoint(NSMidX(rect), NSMidY(rect));
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect(center, screen.frame)) {
            return screen;
        }
    }
    return [NSScreen mainScreen];
}

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

#pragma mark - Keyboard

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type != NSEventTypeKeyDown) {
        return [super performKeyEquivalent:event];
    }
    if (event.keyCode == 53) { // Escape
        if (self.canvasView.ocrMode) {
            [self closeTextRecognizer];
            return YES;
        }
        if (self.canvasView.currentTool == ToolTypeColorPicker && self.canvasView.colorPickerLocked) {
            self.canvasView.colorPickerLocked = NO;
            [self.colorInspector setLocked:NO animated:YES];
            return YES;
        }
        if ([self.firstResponder isKindOfClass:[NSTextView class]]) {
            return [super performKeyEquivalent:event];
        }
        [self close];
        return YES;
    }
    // Never steal shortcuts while the user is editing a canvas text annotation.
    if ([self.firstResponder isKindOfClass:[NSTextView class]] && !self.canvasView.ocrMode) {
        return [super performKeyEquivalent:event];
    }
    // ⌃V does the same as ⌘V, for hands that learned it on Windows.
    if ((event.modifierFlags & NSEventModifierFlagControl) && event.keyCode == 9 && !self.canvasView.ocrMode) {
        [self copyAndClose];
        return YES;
    }
    if (event.modifierFlags & NSEventModifierFlagCommand) {
        BOOL shift = (event.modifierFlags & NSEventModifierFlagShift) != 0;
        NSString *key = [[event.charactersIgnoringModifiers lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([key isEqualToString:@"s"]) {
            [self saveImageAskingWhere:shift || [CSPrefs boolForKey:CSAskWhereToSaveKey]];
            return YES;
        }
        if ([key isEqualToString:@"c"] && !shift) {
            if (self.canvasView.ocrMode) {
                [self.textRecognizerView triggerCopySelection];
            } else if ([CSPrefs boolForKey:CSCloseAfterCopyKey]) {
                [self copyAndClose];
            } else {
                [self copyImage];
            }
            return YES;
        }
        if ([key isEqualToString:@"v"] && !shift && !self.canvasView.ocrMode) {
            [self copyAndClose];
            return YES;
        }
        if ([key isEqualToString:@"c"] && shift) {
            [self toggleTextRecognizer];
            return YES;
        }
        if ([key isEqualToString:@"z"] && shift) {
            if ([self.firstResponder isKindOfClass:[NSTextView class]]) {
                return [super performKeyEquivalent:event];
            }
            [self redo];
            return YES;
        }
        if ([key isEqualToString:@"z"]) {
            if ([self.firstResponder isKindOfClass:[NSTextView class]]) {
                return [super performKeyEquivalent:event];
            }
            [self undo];
            return YES;
        }
        if ([key isEqualToString:@"n"]) {
            [self requestNewCapture];
            return YES;
        }
        if ([key isEqualToString:@"b"] && !shift) {
            [self openInBrowserStudio:nil];
            return YES;
        }
        if ([key isEqualToString:@"l"] && !shift) {
            [self saveToLibrary:nil];
            return YES;
        }
        if ([key isEqualToString:@"m"] && !shift) {
            [self minimizeWindow:nil];
            return YES;
        }
        if ([key isEqualToString:@"w"] && !shift) {
            [self.canvasView commitTextEditorIfNeeded];
            [self close];
            return YES;
        }
    }
    return [super performKeyEquivalent:event];
}

- (void)selectTool:(ToolType)tool {
    self.toolbarView.currentTool = tool;
    [self toolbarView:self.toolbarView didSelectTool:tool];
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 53) {
        if (self.ocrInProgress) {
            [self cancelTextRecognition];
            return;
        }
        if (self.canvasView.currentTool == ToolTypeCrop) {
            [self.canvasView clearPreviewAnnotation];
            [self selectTool:ToolTypeSelect];
            return;
        }
        if (self.canvasView.ocrMode) {
            [self closeTextRecognizer];
            return;
        }
        if (self.canvasView.currentTool == ToolTypeColorPicker && self.canvasView.colorPickerLocked) {
            self.canvasView.colorPickerLocked = NO;
            [self.colorInspector setLocked:NO animated:YES];
            return;
        }
        if (self.canvasView.selectedAnnotation != nil) {
            [self.canvasView clearSelection];
            return;
        }
        [self close];
        return;
    }
    if ([self.firstResponder isKindOfClass:[NSTextView class]]) {
        [super keyDown:event];
        return;
    }
    if ((event.keyCode == 51 || event.keyCode == 117) && self.canvasView.selectedAnnotation != nil) {
        [self.canvasView deleteSelectedAnnotation];
        [self showToast:@"Deleted annotation" duration:1.3];
        return;
    }

    if ((event.keyCode == 36 || event.keyCode == 76) && !self.canvasView.ocrMode) {
        [self copyAndClose];
        return;
    }

    NSString *chars = [event.charactersIgnoringModifiers lowercaseString];
    if (chars.length == 1) {
        unichar ch = [chars characterAtIndex:0];
        ToolType selected = -1;
        switch (ch) {
            case 'v': selected = ToolTypeSelect; break;
            case 'p': selected = ToolTypePencil; break;
            case 'l': selected = ToolTypeLine; break;
            case 'a': selected = ToolTypeArrow; break;
            case 'r': selected = ToolTypeRectangle; break;
            case 'e': selected = ToolTypeEllipse; break;
            case 'h':
            case 'm': selected = ToolTypeMarker; break;
            case 't': selected = ToolTypeText; break;
            case 'b': selected = ToolTypePixelate; break;
            case 'n': selected = ToolTypeCallout; break;
            case 's': selected = ToolTypeSpotlight; break;
            case 'z': selected = ToolTypeLoupe; break;
            case 'k': selected = ToolTypeCrop; break;
            case 'i':
            case 'c': selected = ToolTypeColorPicker; break;
            case 'x':
            case 'd': selected = ToolTypeEraser; break;
            case 'f': {
                BOOL nextFilled = !self.canvasView.shapeFilled;
                self.canvasView.shapeFilled = nextFilled;
                self.toolbarView.shapeFilled = nextFilled;
                [self showToast:nextFilled ? @"Shape fill: On" : @"Shape fill: Off" duration:1.4];
                return;
            }
            case 'w': {
                BOOL nextShadow = !self.canvasView.shapeShadow;
                self.canvasView.shapeShadow = nextShadow;
                self.toolbarView.shapeShadow = nextShadow;
                [self showToast:nextShadow ? @"Drop shadow: On" : @"Drop shadow: Off" duration:1.4];
                return;
            }
            case 'o':
                [self toggleTextRecognizer];
                return;
            case '[': {
                CGFloat w = MAX(self.canvasView.currentLineWidth - 1.0, 1.0);
                self.canvasView.currentLineWidth = w;
                self.toolbarView.currentLineWidth = w;
                return;
            }
            case ']': {
                CGFloat w = MIN(self.canvasView.currentLineWidth + 1.0, 20.0);
                self.canvasView.currentLineWidth = w;
                self.toolbarView.currentLineWidth = w;
                return;
            }
            default: break;
        }
        if (selected != -1) {
            [self selectTool:selected];
            return;
        }
    }
    [super keyDown:event];
}

- (void)cancelOperation:(id)sender {
    [self close];
}

#pragma mark - Actions

- (void)undo {
    [self.canvasView undo];
    [self refreshUndoState];
}

- (void)redo {
    [self.canvasView redo];
    [self refreshUndoState];
}

- (void)refreshUndoState {
    self.toolbarView.canUndo = [self.canvasView canUndo];
    self.toolbarView.canRedo = [self.canvasView canRedo];
}

- (void)requestNewCapture {
    if (self.onNewCapture != nil) {
        self.onNewCapture();
    }
}

- (void)saveImageAskingWhere:(BOOL)ask {
    [self.canvasView commitTextEditorIfNeeded];
    if (!ask) {
        NSError *error = nil;
        NSURL *url = [CSImageOutput saveToFolder:[self.canvasView renderCompositeImage] error:&error];
        if (url != nil) {
            [self showToast:[NSString stringWithFormat:@"Saved to %@", url.URLByDeletingLastPathComponent.lastPathComponent] duration:2.0];
        } else {
            [self showError:[NSString stringWithFormat:@"The picture could not be saved. %@", error.localizedDescription ?: @""]];
        }
        return;
    }
    [NSApp activateIgnoringOtherApps:YES];
    [self makeKeyAndOrderFront:nil];
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.canCreateDirectories = YES;
    panel.directoryURL = [CSPrefs saveFolder];
    NSString *ext = [CSPrefs imageExtension];
    panel.nameFieldStringValue = [CSPrefs newFileNameWithExtension:ext];
    if ([ext isEqualToString:@"jpg"]) {
        panel.allowedContentTypes = @[UTTypeJPEG, UTTypePNG, UTTypeHEIC];
    } else if ([ext isEqualToString:@"heic"]) {
        panel.allowedContentTypes = @[UTTypeHEIC, UTTypeJPEG, UTTypePNG];
    } else {
        panel.allowedContentTypes = @[UTTypePNG, UTTypeJPEG, UTTypeHEIC];
    }
    [panel beginSheetModalForWindow:self completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK || panel.URL == nil) {
            return;
        }
        NSError *error = nil;
        if ([self saveCompositeToURL:panel.URL error:&error]) {
            [self showToast:[NSString stringWithFormat:@"Saved %@", panel.URL.lastPathComponent] duration:2.0];
        } else {
            [self showError:[NSString stringWithFormat:@"The picture could not be saved. %@", error.localizedDescription ?: @""]];
        }
    }];
}

- (BOOL)saveCompositeToURL:(NSURL *)url error:(NSError **)error {
    return [CSImageOutput writeImage:[self.canvasView renderCompositeImage] toURL:url error:error];
}

- (void)copyImage {
    [self.canvasView commitTextEditorIfNeeded];
    if ([CSImageOutput copyImage:[self.canvasView renderCompositeImage]]) {
        [self showToast:@"Copied" duration:1.4];
    } else {
        [self showError:@"The picture could not be copied."];
    }
}

- (void)copyAndClose {
    [self.canvasView commitTextEditorIfNeeded];
    NSImage *image = [self.canvasView renderCompositeImage];
    if (![CSImageOutput copyImage:image]) {
        [self showError:@"The picture could not be copied."];
        return;
    }
    void (^block)(NSImage *) = self.onCopied;
    [self close];
    if (block != nil) {
        block(image);
    }
}

- (void)copyImageForTesting {
    [self copyImage];
}

- (void)cancelTextRecognition {
    if (!self.ocrInProgress) {
        return;
    }
    self.ocrGeneration++;
    self.ocrInProgress = NO;
    self.canvasView.ocrScanning = NO;
    [TextRecognizer cancelActiveRecognition];
    [self.toolbarView setOCRBusy:NO];
    [self showToast:@"Text recognition cancelled" duration:1.5];
}

- (void)toggleTextRecognizer {
    if (self.ocrInProgress) {
        [self cancelTextRecognition];
        return;
    }
    if (self.canvasView.ocrMode) {
        [self closeTextRecognizer];
    } else {
        [self openTextRecognizerWithCompletion:nil];
    }
}

- (void)closeTextRecognizer {
    self.canvasView.ocrMode = NO;
    self.canvasView.ocrScanning = NO;
    self.canvasView.ocrHighlightedIndexes = nil;
    if (self.activePopupView == _textRecognizerView) {
        [self hidePopupPanel];
    } else {
        _textRecognizerView.hidden = YES;
    }
    [self.toolbarView setOCRActive:NO];
    [self makeFirstResponder:self.canvasView];
}

- (void)presentOCRResult:(CSTextRecognitionResult *)result {
    [self presentOCRResult:result autoCopy:NO];
}

- (void)presentOCRResult:(CSTextRecognitionResult *)result autoCopy:(BOOL)autoCopy {
    self.ocrResult = result;
    NSIndexSet *allIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, result.observations.count)];
    self.canvasView.ocrObservations = result.observations;
    self.canvasView.ocrBarcodes = result.barcodes;
    self.canvasView.selectedOCRIndexes = allIndexes;
    self.canvasView.ocrHighlightedIndexes = nil;
    self.canvasView.ocrMode = YES;
    [self.canvasView playOCRRevealAnimation];
    [self.toolbarView setOCRActive:YES];

    TextRecognizerView *ocrView = [self ensureTextRecognizerView];
    [ocrView updateWithResult:result selectedIndexes:allIndexes];
    [self showPopupView:ocrView preferredSize:[ocrView preferredSize]];

    if (autoCopy) {
        NSString *toCopy = [ocrView effectiveTextToCopy];
        if (toCopy.length == 0 && result.barcodes.count > 0) {
            toCopy = result.barcodes.firstObject.payload ?: @"";
        }
        if (toCopy.length > 0) {
            NSPasteboard *pb = [NSPasteboard generalPasteboard];
            [pb clearContents];
            [pb setString:toCopy forType:NSPasteboardTypeString];
            [self.canvasView flashOCRCopiedIndexes:allIndexes];
            [self showToast:[NSString stringWithFormat:@"Copied %lu %@ (%lu chars) — refine or press Esc",
                             (unsigned long)result.observations.count,
                             result.observations.count == 1 ? @"block" : @"blocks",
                             (unsigned long)toCopy.length]
                   duration:3.2];
            return;
        }
    }

    if (result.barcodes.count > 0 && result.observations.count > 0) {
        [self showToast:[NSString stringWithFormat:@"Found %lu text %@ & %lu QR/barcode — click to pick or double-click a line",
                         (unsigned long)result.observations.count,
                         result.observations.count == 1 ? @"block" : @"blocks",
                         (unsigned long)result.barcodes.count]
               duration:3.0];
    } else if (result.barcodes.count > 0) {
        [self showToast:[NSString stringWithFormat:@"Found %lu QR/barcode: %@",
                         (unsigned long)result.barcodes.count,
                         result.barcodes.firstObject.payload]
               duration:3.0];
    } else {
        [self showToast:[NSString stringWithFormat:@"Found %lu text %@ — click blocks, filter, or double-click to copy",
                         (unsigned long)result.observations.count,
                         result.observations.count == 1 ? @"block" : @"blocks"]
               duration:2.8];
    }
}

- (void)presentPrecomputedOCRResult:(CSTextRecognitionResult *)result {
    if (result == nil) {
        return;
    }
    self.ocrGeneration++;
    self.ocrInProgress = NO;
    self.canvasView.ocrScanning = NO;
    [self.toolbarView setOCRBusy:NO];
    [self presentOCRResult:result autoCopy:NO];
}

- (void)openTextRecognizerWithCompletion:(nullable void (^)(BOOL foundText))completion {
    [self openTextRecognizerAutoCopy:NO completion:completion];
}

- (void)openTextRecognizerAutoCopy:(BOOL)autoCopy completion:(nullable void (^)(BOOL foundText))completion {
    [self.canvasView commitTextEditorIfNeeded];
    if (self.ocrInProgress) {
        return;
    }
    if (self.screenshot == nil) {
        [self showToast:@"No screenshot to read" duration:2.0];
        if (completion != nil) {
            completion(NO);
        }
        return;
    }

    NSUInteger gen = ++self.ocrGeneration;
    self.ocrInProgress = YES;
    self.canvasView.ocrScanning = YES;
    [self.toolbarView setOCRBusy:YES];
    [self showToast:@"Scanning text & QR codes…" duration:8.0];

    __weak typeof(self) weakSelf = self;
    void (^finishRecognition)(CSTextRecognitionResult * _Nullable, NSError * _Nullable) = ^(CSTextRecognitionResult * _Nullable result, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil || !strongSelf.ocrInProgress || strongSelf.ocrGeneration != gen) {
                return;
            }
            strongSelf.ocrInProgress = NO;
            strongSelf.canvasView.ocrScanning = NO;
            [strongSelf.toolbarView setOCRBusy:NO];

            if (error != nil) {
                [strongSelf showToast:[NSString stringWithFormat:@"Text recognition failed: %@", error.localizedDescription]
                             duration:3.0];
                if (completion != nil) {
                    completion(NO);
                }
                return;
            }
            NSString *trimmed = [result.fullText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ((trimmed.length == 0 || result.observations.count == 0) && result.barcodes.count == 0) {
                [strongSelf showToast:@"No text or QR codes found in the screenshot" duration:2.4];
                if (completion != nil) {
                    completion(NO);
                }
                return;
            }
            [strongSelf presentOCRResult:result autoCopy:autoCopy];
            if (completion != nil) {
                completion(YES);
            }
        });
    };

    if (self.ocrResult != nil && (self.ocrResult.observations.count > 0 || self.ocrResult.barcodes.count > 0)) {
        finishRecognition(self.ocrResult, nil);
        return;
    }

    [TextRecognizer recognizeQuickTextInImage:self.screenshot completion:^(CSTextRecognitionResult *result, NSError *error) {
        finishRecognition(result, error);
    }];
}

- (BOOL)isOCRBusyForTesting {
    return self.toolbarView.isOCRBusy;
}

- (void)openTextRecognizerForTesting {
    [self openTextRecognizerWithCompletion:nil];
}

- (void)selectOCRBlockIndexesForTesting:(NSIndexSet *)indexes {
    self.canvasView.selectedOCRIndexes = indexes;
    [[self ensureTextRecognizerView] updateSelectedIndexes:indexes];
}

- (void)selectOCRTextRangeForTesting:(NSRange)range {
    [[self ensureTextRecognizerView] setHighlightedRange:range];
}

- (void)copySelectedOCRTextForTesting {
    [[self ensureTextRecognizerView] triggerCopySelection];
}

- (void)copyDetectedBarcodeForTesting {
    [[self ensureTextRecognizerView] triggerCopyBarcode];
}

- (void)copyRecognizedTextForTesting {
    __weak typeof(self) weakSelf = self;
    [self openTextRecognizerWithCompletion:^(BOOL foundText) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (foundText) {
            [[strongSelf ensureTextRecognizerView] triggerCopySelection];
        }
    }];
}

- (void)shareImage {
    [self.canvasView commitTextEditorIfNeeded];
    NSImage *image = [self.canvasView renderCompositeImage];
    NSSharingServicePicker *picker = [[NSSharingServicePicker alloc] initWithItems:@[image]];
    [picker showRelativeToRect:self.toolbarView.bounds
                        ofView:self.toolbarView
                 preferredEdge:NSRectEdgeMinY];
}

- (void)showError:(NSString *)message {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Choxieshoot";
    alert.informativeText = message;
    alert.alertStyle = NSAlertStyleWarning;
    [alert addButtonWithTitle:@"OK"];
    [alert beginSheetModalForWindow:self completionHandler:nil];
}

- (void)showToast:(NSString *)message duration:(NSTimeInterval)duration {
    CGFloat bottom = NSHeight(self.canvasView.frame) < 140.0 ? floor((self.toolbarHeight - 30.0) / 2.0)
                                                             : self.toolbarHeight + kCanvasGap + 14.0;
    [CSControls showToast:message inView:self.contentView bottom:bottom duration:duration];
}

- (void)showToastForTesting:(NSString *)message {
    [self showToast:message duration:3.0];
}

- (void)showColorInspectorForTesting:(NSColor *)color {
    [self closeTextRecognizer];
    self.toolbarView.currentTool = ToolTypeColorPicker;
    self.canvasView.currentTool = ToolTypeColorPicker;
    self.canvasView.colorPickerLocked = YES;
    ColorInspectorView *inspector = [self ensureColorInspector];
    [inspector updateWithColor:color];
    [inspector setLocked:YES animated:YES];
    [self showPopupView:inspector preferredSize:NSMakeSize(240.0, 150.0)];
}

- (void)showTextToolForTesting {
    [self closeTextRecognizer];
    self.toolbarView.currentTool = ToolTypeText;
    self.canvasView.currentTool = ToolTypeText;
    TextOptionsView *opts = [self ensureTextOptions];
    [opts setFontSize:self.canvasView.textFontSize
                 bold:self.canvasView.textBold
           background:self.canvasView.textBackground];
    [self showPopupView:opts preferredSize:[opts preferredSize]];
}

- (void)selectToolForTesting:(NSInteger)toolType {
    [self selectTool:(ToolType)toolType];
}

- (NSRect)activePopupScreenFrameForTesting {
    if (_popupPanel != nil && _popupPanel.isVisible && self.activePopupView != nil) {
        return _popupPanel.frame;
    }
    return NSZeroRect;
}

- (NSRect)canvasScreenFrameForTesting {
    if (self.canvasView == nil) {
        return NSZeroRect;
    }
    NSRect winRect = [self.canvasView convertRect:self.canvasView.bounds toView:nil];
    return [self convertRectToScreen:winRect];
}

- (void)addSampleTextForTesting {
    self.canvasView.textFontSize = 26.0;
    self.canvasView.textBold = YES;
    self.canvasView.textBackground = YES;
    Annotation *annotation = [Annotation new];
    annotation.toolType = ToolTypeText;
    annotation.color = [NSColor whiteColor];
    annotation.lineWidth = 0;
    annotation.text = @"Hello from Choxieshoot\nMulti-line text with a background";
    annotation.textPosition = NSMakePoint(40, 360);
    annotation.fontSize = 26.0;
    annotation.bold = YES;
    annotation.textBackground = YES;
    NSFont *font = [NSFont systemFontOfSize:26 weight:NSFontWeightBold];
    CGFloat maxWidth = 0;
    NSArray *lines = [annotation.text componentsSeparatedByString:@"\n"];
    NSDictionary *attributes = @{NSFontAttributeName: font,
                                 NSForegroundColorAttributeName: [NSColor whiteColor]};
    for (NSString *line in lines) {
        maxWidth = MAX(maxWidth, [line sizeWithAttributes:attributes].width);
    }
    annotation.path = [NSBezierPath bezierPathWithRect:NSMakeRect(40, 360 - 32.0 * lines.count,
                                                                  maxWidth, 32.0 * lines.count)];
    [self.canvasView addAnnotation:annotation];
}

#pragma mark - CanvasViewDelegate

- (void)canvasViewDidChangeAnnotations:(CanvasView *)canvas {
    [self refreshUndoState];
}

- (void)canvasView:(CanvasView *)canvas didPickColor:(NSColor *)color {
    self.toolbarView.currentColor = color;
    ColorInspectorView *inspector = [self ensureColorInspector];
    [inspector updateWithColor:color];
    [inspector setLocked:YES animated:YES];
}

- (void)canvasView:(CanvasView *)canvas didHoverColor:(NSColor *)color atPoint:(NSPoint)point {
    ColorInspectorView *inspector = [self ensureColorInspector];
    if (!inspector.isLocked) {
        [inspector updateWithColor:color];
    }
}

- (void)canvasView:(CanvasView *)canvas didChangeLineWidth:(CGFloat)width {
    self.toolbarView.currentLineWidth = width;
}

- (void)canvasView:(CanvasView *)canvas didChangeSelectedOCRIndexes:(NSIndexSet *)selectedIndexes {
    [_textRecognizerView updateSelectedIndexes:selectedIndexes];
}

- (void)canvasView:(CanvasView *)canvas didDoubleClickOCRIndex:(NSUInteger)index {
    if (index >= self.ocrResult.observations.count) return;
    NSIndexSet *one = [NSIndexSet indexSetWithIndex:index];
    TextRecognizerView *tv = [self ensureTextRecognizerView];
    NSString *text = [self.ocrResult formattedTextForObservationIndexes:one
                                                                 format:tv.formatMode
                                                                 filter:tv.extractFilter
                                                          caseTransform:tv.caseTransform];
    if (text.length == 0) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:text forType:NSPasteboardTypeString];
    [self.canvasView flashOCRCopiedIndexes:one];
    NSString *preview = text.length > 36 ? [[text substringToIndex:35] stringByAppendingString:@"…"] : text;
    [self showToast:[NSString stringWithFormat:@"Copied “%@”", preview] duration:2.2];
}

- (void)canvasView:(CanvasView *)canvas didResizeCanvasToImage:(NSImage *)image {
    self.screenshot = image;
    self.ocrResult = nil;
    if (self.canvasView.ocrMode) {
        [self closeTextRecognizer];
    }
    [self selectTool:ToolTypeSelect];

    NSSize displaySize = self.canvasView.bounds.size;
    NSScreen *targetScreen = [self screenContainingRect:self.frame];
    NSRect visible = targetScreen != nil ? targetScreen.visibleFrame : [NSScreen mainScreen].visibleFrame;
    CGFloat minimumWidth = MIN(kMinContentWidth, MAX(visible.size.width - 20.0, 360.0));
    CGFloat contentWidth = MAX(displaySize.width, minimumWidth);
    CGFloat toolbarHeight = [ToolbarView preferredHeightForWidth:contentWidth];
    CGFloat contentHeight = displaySize.height + toolbarHeight + kCanvasGap + kHeaderHeight;
    self.toolbarHeight = toolbarHeight;

    CGFloat imageInset = floor((contentWidth - displaySize.width) / 2.0);
    NSRect oldFrame = self.frame;
    CGFloat originX = MIN(MAX(oldFrame.origin.x, NSMinX(visible)), NSMaxX(visible) - contentWidth);
    CGFloat originY = MIN(MAX(oldFrame.origin.y, NSMinY(visible)), NSMaxY(visible) - contentHeight);

    [self setFrame:NSMakeRect(originX, originY, contentWidth, contentHeight) display:YES animate:NO];
    self.contentView.frame = NSMakeRect(0, 0, contentWidth, contentHeight);
    self.headerBar.frame = NSMakeRect(0, contentHeight - kHeaderHeight, contentWidth, kHeaderHeight);
    [self layoutHeaderBarForWidth:contentWidth displaySize:displaySize];
    self.canvasView.frame = NSMakeRect(imageInset, toolbarHeight + kCanvasGap, displaySize.width, displaySize.height);
    self.toolbarView.frame = NSMakeRect(0, 0, contentWidth, toolbarHeight);
    if (self.activePopupView != nil && !NSEqualSizes(self.activePopupSize, NSZeroSize)) {
        [self repositionPopupPanelForSize:self.activePopupSize];
    }

    [self showToast:[NSString stringWithFormat:@"Canvas %ld × %ld",
                     (long)lround(displaySize.width), (long)lround(displaySize.height)]
           duration:1.8];
}

#pragma mark - TextRecognizerViewDelegate

- (void)textRecognizerView:(TextRecognizerView *)view didCopyText:(NSString *)text {
    [self showToast:[NSString stringWithFormat:@"Copied %lu characters", (unsigned long)text.length]
           duration:2.0];
}

- (void)textRecognizerView:(TextRecognizerView *)view didCopyBlockIndexes:(NSIndexSet *)indexes appended:(BOOL)appended {
    [self.canvasView flashOCRCopiedIndexes:indexes];
    if (appended) {
        [self showToast:@"Appended to clipboard!" duration:2.0];
        return;
    }
    if ([CSPrefs boolForKey:CSOCRCloseAfterCopyKey] && getenv("CS_TEST_MODE") == NULL) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.36 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf close];
        });
    }
}

- (void)textRecognizerView:(TextRecognizerView *)view didHighlightMatchingIndexes:(nullable NSIndexSet *)indexes {
    self.canvasView.ocrHighlightedIndexes = indexes;
}

- (void)textRecognizerView:(TextRecognizerView *)view didChangePreferredSize:(NSSize)size {
    if (self.activePopupView == view) {
        [self showPopupView:view preferredSize:size];
    }
}

- (void)textRecognizerViewDidRequestInvertBlocks:(TextRecognizerView *)view {
    NSUInteger count = self.ocrResult.observations.count;
    NSMutableIndexSet *inv = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < count; i++) {
        if (![self.canvasView.selectedOCRIndexes containsIndex:i]) {
            [inv addIndex:i];
        }
    }
    self.canvasView.selectedOCRIndexes = inv;
    [self.textRecognizerView updateSelectedIndexes:inv];
}

- (void)textRecognizerViewDidRequestSelectAllBlocks:(TextRecognizerView *)view {
    NSUInteger count = self.ocrResult.observations.count;
    NSIndexSet *all = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, count)];
    self.canvasView.selectedOCRIndexes = all;
    [self.textRecognizerView updateSelectedIndexes:all];
}

- (void)textRecognizerViewDidRequestClearBlocks:(TextRecognizerView *)view {
    NSIndexSet *empty = [NSIndexSet indexSet];
    self.canvasView.selectedOCRIndexes = empty;
    [self.textRecognizerView updateSelectedIndexes:empty];
}

- (void)textRecognizerViewDidRequestClose:(TextRecognizerView *)view {
    [self closeTextRecognizer];
}

#pragma mark - ToolbarViewDelegate

- (void)toolbarView:(ToolbarView *)toolbar didSelectTool:(ToolType)tool {
    if (self.canvasView.ocrMode) {
        [self closeTextRecognizer];
    }
    self.canvasView.currentTool = tool;
    BOOL sampling = (tool == ToolTypeColorPicker);
    if (sampling) {
        ColorInspectorView *inspector = [self ensureColorInspector];
        self.canvasView.colorPickerLocked = NO;
        [inspector setLocked:NO animated:NO];
        [inspector updateWithColor:nil];
        [self showPopupView:inspector preferredSize:NSMakeSize(240.0, 150.0)];
        [self makeFirstResponder:self.canvasView];
        return;
    }

    switch (tool) {
        case ToolTypeText: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts setFontSize:self.canvasView.textFontSize
                         bold:self.canvasView.textBold
                   background:self.canvasView.textBackground];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        case ToolTypeSpotlight: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts configureForSpotlightShape:self.canvasView.spotlightShape
                                  dimOpacity:self.canvasView.spotlightDimOpacity
                                     feather:self.canvasView.spotlightFeather];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        case ToolTypePixelate: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts configureForRedactMode:self.canvasView.redactMode];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        case ToolTypeArrow: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts configureForArrowCurved:self.canvasView.arrowCurved];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        case ToolTypeRectangle: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts configureForRectangleRounded:self.canvasView.shapeRounded];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        case ToolTypeCallout: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts configureForCalloutSpeechBubble:self.canvasView.calloutSpeechBubble];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        case ToolTypeLoupe: {
            TextOptionsView *opts = [self ensureTextOptions];
            [opts configureForLoupeMagnification:self.canvasView.loupeMagnification];
            [self showPopupView:opts preferredSize:[opts preferredSize]];
            break;
        }
        default:
            [self hidePopupPanel];
            break;
    }
    [self makeFirstResponder:self.canvasView];
}

- (void)toolbarView:(ToolbarView *)toolbar didSelectColor:(NSColor *)color {
    self.canvasView.currentColor = color;
}

- (void)toolbarView:(ToolbarView *)toolbar didChangeLineWidth:(CGFloat)width {
    self.canvasView.currentLineWidth = width;
}

- (void)toolbarView:(ToolbarView *)toolbar didChangeShapeFilled:(BOOL)filled {
    self.canvasView.shapeFilled = filled;
}

- (void)toolbarView:(ToolbarView *)toolbar didChangeShapeDashed:(BOOL)dashed {
    self.canvasView.shapeDashed = dashed;
}

- (void)toolbarView:(ToolbarView *)toolbar didChangeShapeShadow:(BOOL)shadow {
    self.canvasView.shapeShadow = shadow;
}

- (void)toolbarViewDidRequestUndo:(ToolbarView *)toolbar {
    [self undo];
}

- (void)toolbarViewDidRequestRedo:(ToolbarView *)toolbar {
    [self redo];
}

- (void)toolbarViewDidRequestCopyText:(ToolbarView *)toolbar {
    [self toggleTextRecognizer];
}

- (void)toolbarViewDidRequestNewCapture:(ToolbarView *)toolbar {
    [self requestNewCapture];
}

- (void)toolbarViewDidRequestSave:(ToolbarView *)toolbar {
    [self saveImageAskingWhere:[CSPrefs boolForKey:CSAskWhereToSaveKey]];
}

- (void)toolbarViewDidRequestCopy:(ToolbarView *)toolbar {
    [CSPrefs boolForKey:CSCloseAfterCopyKey] ? [self copyAndClose] : [self copyImage];
}

- (void)toolbarViewDidRequestShare:(ToolbarView *)toolbar {
    [self shareImage];
}

- (void)toolbarViewDidRequestStudio:(ToolbarView *)toolbar {
    [self openInBrowserStudio:nil];
}

#pragma mark - NSWindowDelegate & Cleanup

- (void)performCleanupOnClose {
    if (self.didCleanUp) {
        return;
    }
    self.didCleanUp = YES;
    self.ocrGeneration++;
    self.ocrInProgress = NO;
    [[CSHoverTooltipManager sharedManager] cancelHover];

    [self.canvasView tearDown];
    self.canvasView.delegate = nil;
    self.toolbarView.delegate = nil;
    _textRecognizerView.delegate = nil;
    _colorInspector.onToggleLock = nil;
    _textOptions.onChange = nil;
    _textOptions.onSpotlightChange = nil;
    _textOptions.onRedactChange = nil;
    _textOptions.onArrowChange = nil;
    _textOptions.onRectChange = nil;
    _textOptions.onCalloutChange = nil;
    _textOptions.onLoupeChange = nil;
    _textOptions.onRequestClose = nil;

    [self hidePopupPanel];
    if (_popupPanel != nil) {
        _popupPanel.onEscape = nil;
        _popupPanel.contentView = [[NSView alloc] initWithFrame:NSZeroRect];
        [_popupPanel close];
        _popupPanel = nil;
    }

    NSButton *miniBtn = [self standardWindowButton:NSWindowMiniaturizeButton];
    miniBtn.target = nil;
    self.headerPinButton.target = nil;

    self.screenshot = nil;
    self.ocrResult = nil;
    self.miniwindowImage = nil;
    self.canvasView = nil;
    self.toolbarView = nil;
    self.colorInspector = nil;
    self.textOptions = nil;
    self.textRecognizerView = nil;
    self.headerBar = nil;
    self.contentView = [[NSView alloc] initWithFrame:NSZeroRect];

    self.onNewCapture = nil;
    self.onCopied = nil;
    EditorWindowCloseBlock closeBlock = self.onClose;
    self.onClose = nil;
    if (closeBlock != nil) {
        closeBlock(self);
    }
    malloc_zone_pressure_relief(NULL, 0);
}

- (void)close {
    [self orderOut:nil];
    [self performCleanupOnClose];
    [super close];
}

- (void)windowWillClose:(NSNotification *)notification {
    [self performCleanupOnClose];
}

@end
