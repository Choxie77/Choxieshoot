#import "CSHoverTooltip.h"
#import "CSTheme.h"
#import <QuartzCore/QuartzCore.h>

@interface CSWeakViewBox : NSObject
@property (nonatomic, weak, nullable) NSView *view;
@end

@implementation CSWeakViewBox
@end

@interface CSHoverTooltipItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *shortcut;
@property (nonatomic, copy) NSString *explanation;
@end

@implementation CSHoverTooltipItem
@end

@interface CSHoverTooltipPanel : NSPanel
@end

@implementation CSHoverTooltipPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface CSHoverTooltipManager ()

@property (nonatomic, strong) NSMapTable<NSView *, CSHoverTooltipItem *> *registeredViews;
@property (nonatomic, strong, nullable) id localEventMonitor;
@property (nonatomic, strong, nullable) NSTimer *hoverTimer;
@property (nonatomic, strong, nullable) NSTimer *watcherTimer;

@property (nonatomic, weak, nullable) NSView *pendingView;
@property (nonatomic, strong, nullable) CSHoverTooltipItem *pendingItem;
@property (nonatomic, copy, nullable) NSString *pendingIdentifier;
@property (nonatomic, weak, nullable) NSWindow *pendingWindow;
@property (nonatomic) NSRect pendingAnchorRect;
@property (nonatomic) BOOL isTestingHover;

@property (nonatomic, strong, nullable) CSHoverTooltipPanel *panel;
@property (nonatomic, strong, nullable) NSView *cardView;
@property (nonatomic, strong, nullable) NSTextField *titleLabel;
@property (nonatomic, strong, nullable) NSTextField *shortcutBadge;
@property (nonatomic, strong, nullable) NSTextField *explanationLabel;
@property (nonatomic) CFAbsoluteTime lastTooltipShownOrHiddenAt;

@property (nonatomic, readwrite) BOOL isTooltipVisible;
@property (nonatomic, readwrite) BOOL isPinnedByRightClick;
@property (nonatomic, copy, nullable, readwrite) NSString *visibleTooltipTitle;
@property (nonatomic, copy, nullable, readwrite) NSString *visibleTooltipExplanation;

@end

@implementation CSHoverTooltipManager

+ (instancetype)sharedManager {
    static CSHoverTooltipManager *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[CSHoverTooltipManager alloc] init];
    });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _hoverDelay = 1.2;
        _registeredViews = [NSMapTable mapTableWithKeyOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPersonality)
                                                 valueOptions:NSPointerFunctionsStrongMemory];
    }
    return self;
}

- (void)dealloc {
    [_hoverTimer invalidate];
    [_watcherTimer invalidate];
    if (_localEventMonitor != nil) {
        [NSEvent removeMonitor:_localEventMonitor];
        _localEventMonitor = nil;
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)ensureObserversInstalled {
    if (self.localEventMonitor != nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    NSEventMask mask = (NSEventMaskMouseMoved |
                        NSEventMaskLeftMouseDown |
                        NSEventMaskRightMouseDown |
                        NSEventMaskOtherMouseDown |
                        NSEventMaskKeyDown |
                        NSEventMaskScrollWheel);
    self.localEventMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask
                                                                   handler:^NSEvent * _Nullable(NSEvent *event) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf != nil) {
            return [strongSelf handleLocalEvent:event];
        }
        return event;
    }];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleWindowWillClose:)
                                                 name:NSWindowWillCloseNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleAppResigned:)
                                                 name:NSApplicationDidResignActiveNotification
                                               object:nil];
}

- (void)handleWindowWillClose:(NSNotification *)note {
    NSWindow *closing = note.object;
    if (closing == self.pendingWindow || closing == self.pendingView.window) {
        [self cancelHover];
    }
}

- (void)handleAppResigned:(NSNotification *)note {
    [self cancelHover];
}

- (void)registerView:(NSView *)view
               title:(NSString *)title
            shortcut:(nullable NSString *)shortcut
         explanation:(NSString *)explanation {
    if (view == nil || title.length == 0 || explanation.length == 0) {
        return;
    }
    [self ensureObserversInstalled];

    CSHoverTooltipItem *item = [[CSHoverTooltipItem alloc] init];
    item.title = title;
    item.shortcut = (shortcut.length > 0) ? shortcut : nil;
    item.explanation = explanation;
    [self.registeredViews setObject:item forKey:view];

    // Prevent macOS's native tooltip from popping up early and colliding with the 1.2s explainer.
    view.toolTip = nil;
    if ([view accessibilityLabel].length == 0) {
        NSString *acc = shortcut.length > 0
            ? [NSString stringWithFormat:@"%@ (%@) — %@", title, shortcut, explanation]
            : [NSString stringWithFormat:@"%@ — %@", title, explanation];
        [view setAccessibilityLabel:acc];
    }

    // Attach NSTrackingArea so hover enter/exit works reliably even on inactive/non-key NSPanel windows.
    BOOL hasArea = NO;
    for (NSTrackingArea *existing in view.trackingAreas) {
        if (existing.owner == self) {
            hasArea = YES;
            break;
        }
    }
    if (!hasArea) {
        CSWeakViewBox *box = [[CSWeakViewBox alloc] init];
        box.view = view;
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:view.bounds
                                                           options:(NSTrackingMouseEnteredAndExited |
                                                                    NSTrackingActiveAlways |
                                                                    NSTrackingInVisibleRect)
                                                             owner:self
                                                          userInfo:@{@"box": box}];
        [view addTrackingArea:area];
    }
}

- (void)mouseEntered:(NSEvent *)event {
    if (self.isTestingHover || self.isPinnedByRightClick) {
        return;
    }
    CSWeakViewBox *box = event.trackingArea.userInfo[@"box"];
    NSView *view = box.view;
    if (view == nil || view.isHiddenOrHasHiddenAncestor || view.window == nil || !view.window.isVisible) {
        return;
    }
    CSHoverTooltipItem *item = [self.registeredViews objectForKey:view];
    if (item == nil) {
        return;
    }
    if (view == self.pendingView && (self.hoverTimer != nil || self.isTooltipVisible)) {
        return;
    }
    [self startHoverForView:view item:item testing:NO];
}

- (void)mouseExited:(NSEvent *)event {
    if (self.isTestingHover || self.isPinnedByRightClick) {
        return;
    }
    CSWeakViewBox *box = event.trackingArea.userInfo[@"box"];
    NSView *view = box.view;
    if (view != nil && view == self.pendingView) {
        [self cancelHoverKeepingGrace:YES];
    }
}

- (nullable NSView *)registeredViewAtScreenPoint:(NSPoint)screenPoint
                                   eventWindow:(nullable NSWindow *)eventWindow
                                       itemOut:(CSHoverTooltipItem * _Nullable * _Nullable)itemOut {
    NSWindow *topWin = nil;
    if (eventWindow != nil && eventWindow != self.panel && eventWindow.isVisible &&
        NSPointInRect(screenPoint, eventWindow.frame)) {
        topWin = eventWindow;
    }

    if (topWin == nil) {
        NSInteger winNum = [NSWindow windowNumberAtPoint:screenPoint belowWindowWithWindowNumber:0];
        if (self.panel != nil && winNum == self.panel.windowNumber) {
            winNum = [NSWindow windowNumberAtPoint:screenPoint belowWindowWithWindowNumber:self.panel.windowNumber];
        }
        NSWindow *w = (winNum > 0) ? [NSApp windowWithWindowNumber:winNum] : nil;
        if (w != nil && w != self.panel && w.isVisible) {
            topWin = w;
        }
    }

    if (topWin == nil) {
        // Note: [NSApp windows] includes NSPanel windows, whereas [NSApp orderedWindows] excludes them.
        NSWindow *bestCandidateWin = nil;
        for (NSWindow *w in [NSApp windows]) {
            if (w == nil || !w.isVisible || w == self.panel) {
                continue;
            }
            if (!NSPointInRect(screenPoint, w.frame)) {
                continue;
            }
            if (bestCandidateWin == nil ||
                w.level > bestCandidateWin.level ||
                (w.level == bestCandidateWin.level && w.isKeyWindow && !bestCandidateWin.isKeyWindow)) {
                bestCandidateWin = w;
            }
        }
        topWin = bestCandidateWin;
    }

    if (topWin == nil) {
        if (itemOut != NULL) {
            *itemOut = nil;
        }
        return nil;
    }

    NSPoint winPt = [topWin convertPointFromScreen:screenPoint];
    NSView *bestView = nil;
    CSHoverTooltipItem *bestItem = nil;
    CGFloat bestArea = CGFLOAT_MAX;

    for (NSView *candidateView in [self.registeredViews keyEnumerator]) {
        if (candidateView.window != topWin || candidateView.isHiddenOrHasHiddenAncestor) {
            continue;
        }
        NSPoint localPt = [candidateView convertPoint:winPt fromView:nil];
        if (NSPointInRect(localPt, NSInsetRect(candidateView.bounds, -1.0, -1.0))) {
            CGFloat area = NSWidth(candidateView.bounds) * NSHeight(candidateView.bounds);
            if (area < bestArea) {
                bestArea = area;
                bestView = candidateView;
                bestItem = [self.registeredViews objectForKey:candidateView];
            }
        }
    }

    if (itemOut != NULL) {
        *itemOut = bestItem;
    }
    return bestView;
}

- (nullable NSEvent *)handleLocalEvent:(NSEvent *)event {
    if (self.isTestingHover) {
        return event;
    }

    BOOL isRightOrCtrlClick = (event.type == NSEventTypeRightMouseDown) ||
        (event.type == NSEventTypeLeftMouseDown && (event.modifierFlags & NSEventModifierFlagControl) != 0);
    if (isRightOrCtrlClick) {
        CSHoverTooltipItem *matchedItem = nil;
        NSView *matchedView = [self registeredViewAtScreenPoint:[NSEvent mouseLocation]
                                                    eventWindow:event.window
                                                        itemOut:&matchedItem];
        if (matchedView != nil && matchedItem != nil) {
            [self showTooltipImmediatelyForView:matchedView item:matchedItem pinned:YES];
            return nil; // Consume right-click on registered feature controls so explainer card stays clean
        }
        [self cancelHover];
        return event;
    }

    if (event.type != NSEventTypeMouseMoved) {
        self.isPinnedByRightClick = NO;
        self.lastTooltipShownOrHiddenAt = 0.0;
        [self cancelHover];
        return event;
    }

    if (self.isPinnedByRightClick || self.registeredViews.count == 0 || [NSEvent pressedMouseButtons] != 0) {
        return event;
    }

    CSHoverTooltipItem *matchedItem = nil;
    NSView *matchedView = [self registeredViewAtScreenPoint:[NSEvent mouseLocation]
                                                eventWindow:event.window
                                                    itemOut:&matchedItem];

    if (matchedView != nil && matchedItem != nil) {
        if (matchedView == self.pendingView && (self.hoverTimer != nil || self.isTooltipVisible)) {
            return event;
        }
        [self startHoverForView:matchedView item:matchedItem testing:NO];
        return event;
    }

    // If a custom-drawn region is active and cursor is still inside it, let that view's mouseMoved maintain it.
    if (self.pendingIdentifier != nil && self.pendingWindow != nil &&
        NSPointInRect([NSEvent mouseLocation], NSInsetRect(self.pendingAnchorRect, -2.0, -2.0))) {
        return event;
    }

    [self cancelHoverKeepingGrace:YES];
    return event;
}

- (void)showTooltipImmediatelyForView:(NSView *)view item:(CSHoverTooltipItem *)item pinned:(BOOL)pinned {
    if (view == nil || item == nil || view.window == nil || !view.window.isVisible) {
        return;
    }
    [self cancelHoverKeepingGrace:NO];
    NSRect winRect = [view convertRect:view.bounds toView:nil];
    NSRect screenRect = [view.window convertRectToScreen:winRect];

    self.pendingView = view;
    self.pendingItem = item;
    self.pendingIdentifier = nil;
    self.pendingWindow = view.window;
    self.pendingAnchorRect = screenRect;
    self.isTestingHover = NO;
    self.isPinnedByRightClick = pinned;
    [self showTooltipWithItem:item anchorScreenRect:screenRect instant:NO];
}

- (void)showRegionImmediatelyWithIdentifier:(NSString *)identifier
                                 screenRect:(NSRect)anchorScreenRect
                                   inWindow:(NSWindow *)window
                                      title:(NSString *)title
                                   shortcut:(nullable NSString *)shortcut
                                explanation:(NSString *)explanation {
    if (identifier.length == 0 || window == nil || title.length == 0 || explanation.length == 0) {
        return;
    }
    [self ensureObserversInstalled];
    [self cancelHoverKeepingGrace:NO];

    CSHoverTooltipItem *item = [[CSHoverTooltipItem alloc] init];
    item.title = title;
    item.shortcut = (shortcut.length > 0) ? shortcut : nil;
    item.explanation = explanation;

    self.pendingView = nil;
    self.pendingItem = item;
    self.pendingIdentifier = identifier;
    self.pendingWindow = window;
    self.pendingAnchorRect = anchorScreenRect;
    self.isTestingHover = NO;
    self.isPinnedByRightClick = YES;
    [self showTooltipWithItem:item anchorScreenRect:anchorScreenRect instant:NO];
}

- (void)hoverRegionWithIdentifier:(NSString *)identifier
                       screenRect:(NSRect)anchorScreenRect
                         inWindow:(NSWindow *)window
                            title:(NSString *)title
                         shortcut:(nullable NSString *)shortcut
                      explanation:(NSString *)explanation {
    if (identifier.length == 0 || window == nil || title.length == 0 || explanation.length == 0) {
        [self cancelHoverKeepingGrace:YES];
        return;
    }
    [self ensureObserversInstalled];

    if (self.pendingIdentifier != nil &&
        [self.pendingIdentifier isEqualToString:identifier] &&
        self.pendingWindow == window &&
        (self.hoverTimer != nil || self.isTooltipVisible)) {
        self.pendingAnchorRect = anchorScreenRect;
        return;
    }

    BOOL shouldOpenInstantly = [self isInstantEligible];
    [self cancelHoverKeepingGrace:YES];
    CSHoverTooltipItem *item = [[CSHoverTooltipItem alloc] init];
    item.title = title;
    item.shortcut = (shortcut.length > 0) ? shortcut : nil;
    item.explanation = explanation;

    self.pendingView = nil;
    self.pendingItem = item;
    self.pendingIdentifier = identifier;
    self.pendingWindow = window;
    self.pendingAnchorRect = anchorScreenRect;
    self.isTestingHover = NO;
    if (shouldOpenInstantly) {
        [self showTooltipWithItem:item anchorScreenRect:anchorScreenRect instant:YES];
    } else {
        [self scheduleHoverTimer];
    }
}

- (BOOL)isInstantEligible {
    if (self.isTooltipVisible) {
        return YES;
    }
    if (self.lastTooltipShownOrHiddenAt > 0.0 &&
        (CFAbsoluteTimeGetCurrent() - self.lastTooltipShownOrHiddenAt) <= 0.45) {
        return YES;
    }
    return NO;
}

- (void)startHoverForView:(NSView *)view item:(CSHoverTooltipItem *)item testing:(BOOL)testing {
    BOOL shouldOpenInstantly = !testing && [self isInstantEligible];
    [self cancelHoverKeepingGrace:!testing];
    if (view == nil || item == nil || view.window == nil) {
        return;
    }
    NSRect winRect = [view convertRect:view.bounds toView:nil];
    NSRect screenRect = [view.window convertRectToScreen:winRect];

    self.pendingView = view;
    self.pendingItem = item;
    self.pendingIdentifier = nil;
    self.pendingWindow = view.window;
    self.pendingAnchorRect = screenRect;
    self.isTestingHover = testing;
    if (shouldOpenInstantly) {
        [self showTooltipWithItem:item anchorScreenRect:screenRect instant:YES];
    } else {
        [self scheduleHoverTimer];
    }
}

- (void)scheduleHoverTimer {
    [self.hoverTimer invalidate];
    __weak typeof(self) weakSelf = self;
    NSTimeInterval delay = MAX(0.05, self.hoverDelay);
    NSTimer *timer = [NSTimer timerWithTimeInterval:delay repeats:NO block:^(NSTimer * _Nonnull t) {
        (void)t;
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf hoverTimerFired];
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    self.hoverTimer = timer;
}

- (void)hoverTimerFired {
    self.hoverTimer = nil;
    CSHoverTooltipItem *item = self.pendingItem;
    NSWindow *win = self.pendingWindow;
    if (item == nil || win == nil || !win.isVisible) {
        [self cancelHover];
        return;
    }

    NSRect anchor = self.pendingAnchorRect;
    if (self.pendingView != nil) {
        if (self.pendingView.isHiddenOrHasHiddenAncestor || self.pendingView.window != win) {
            [self cancelHover];
            return;
        }
        NSRect winRect = [self.pendingView convertRect:self.pendingView.bounds toView:nil];
        anchor = [win convertRectToScreen:winRect];
        self.pendingAnchorRect = anchor;
    }

    if (!self.isTestingHover) {
        NSPoint mouse = [NSEvent mouseLocation];
        if (!NSPointInRect(mouse, NSInsetRect(anchor, -3.0, -3.0))) {
            [self cancelHover];
            return;
        }
    }

    [self showTooltipWithItem:item anchorScreenRect:anchor instant:NO];
}

- (void)ensurePanelBuilt {
    if (self.panel != nil) {
        return;
    }
    CSHoverTooltipPanel *panel = [[CSHoverTooltipPanel alloc] initWithContentRect:NSMakeRect(0, 0, 240, 64)
                                                                        styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                                          backing:NSBackingStoreBuffered
                                                                            defer:NO];
    panel.floatingPanel = YES;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.hidesOnDeactivate = NO;
    panel.releasedWhenClosed = NO;
    panel.opaque = NO;
    panel.backgroundColor = [NSColor clearColor];
    panel.hasShadow = YES;
    panel.ignoresMouseEvents = YES;
    panel.level = NSScreenSaverWindowLevel + 1;
    panel.collectionBehavior = (NSWindowCollectionBehaviorCanJoinAllSpaces |
                                NSWindowCollectionBehaviorFullScreenAuxiliary |
                                NSWindowCollectionBehaviorTransient |
                                NSWindowCollectionBehaviorIgnoresCycle);

    NSView *card = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 240, 64)];
    card.wantsLayer = YES;
    card.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
    card.layer.cornerRadius = CSRadiusMedium;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [CSTheme border].CGColor;
    card.layer.masksToBounds = YES;
    panel.contentView = card;
    self.cardView = card;

    NSTextField *titleLbl = [NSTextField labelWithString:@""];
    titleLbl.font = [NSFont systemFontOfSize:12.0 weight:NSFontWeightSemibold];
    titleLbl.textColor = [CSTheme text];
    titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:titleLbl];
    self.titleLabel = titleLbl;

    NSTextField *badge = [NSTextField labelWithString:@""];
    badge.font = [NSFont monospacedSystemFontOfSize:10.0 weight:NSFontWeightMedium];
    badge.textColor = [CSTheme text];
    badge.alignment = NSTextAlignmentCenter;
    badge.wantsLayer = YES;
    badge.layer.backgroundColor = [CSTheme pillSurface].CGColor;
    badge.layer.cornerRadius = CSRadiusSmall;
    badge.layer.borderWidth = 1.0;
    badge.layer.borderColor = [CSTheme border].CGColor;
    [card addSubview:badge];
    self.shortcutBadge = badge;

    NSTextField *descLbl = [NSTextField wrappingLabelWithString:@""];
    descLbl.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightRegular];
    descLbl.textColor = [CSTheme mutedText];
    descLbl.maximumNumberOfLines = 4;
    descLbl.lineBreakMode = NSLineBreakByWordWrapping;
    [card addSubview:descLbl];
    self.explanationLabel = descLbl;

    self.panel = panel;
}

- (void)showTooltipWithItem:(CSHoverTooltipItem *)item anchorScreenRect:(NSRect)anchor instant:(BOOL)instant {
    [self ensurePanelBuilt];

    NSAppearance *appAppearance = self.pendingView.effectiveAppearance ?: (self.pendingWindow.effectiveAppearance ?: NSApp.effectiveAppearance);
    self.panel.appearance = appAppearance;
    self.panel.level = MAX(NSScreenSaverWindowLevel + 1, self.pendingWindow.level + 1);

    NSView *appearanceSource = self.pendingView ?: self.panel.contentView;
    [CSTheme drawForView:appearanceSource block:^{
        self.cardView.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
        self.cardView.layer.borderColor = [CSTheme border].CGColor;
        self.shortcutBadge.layer.backgroundColor = [CSTheme pillSurface].CGColor;
        self.shortcutBadge.layer.borderColor = [CSTheme border].CGColor;
        self.titleLabel.textColor = [CSTheme text];
        self.shortcutBadge.textColor = [CSTheme text];
        self.explanationLabel.textColor = [CSTheme mutedText];
    }];

    self.titleLabel.stringValue = item.title;
    self.explanationLabel.stringValue = item.explanation;

    BOOL hasShortcut = item.shortcut.length > 0;
    self.shortcutBadge.hidden = !hasShortcut;
    CGFloat badgeW = 0.0;
    CGFloat badgeH = 18.0;
    if (hasShortcut) {
        self.shortcutBadge.stringValue = item.shortcut;
        NSSize bsz = [item.shortcut sizeWithAttributes:@{NSFontAttributeName: self.shortcutBadge.font}];
        badgeW = ceil(bsz.width + 12.0);
    }

    CGFloat padX = 12.0;
    CGFloat padY = 10.0;
    CGFloat maxBodyW = 256.0;

    NSSize titleSz = [item.title sizeWithAttributes:@{NSFontAttributeName: self.titleLabel.font}];
    CGFloat headerW = ceil(titleSz.width) + (hasShortcut ? (8.0 + badgeW) : 0.0);

    NSRect expRect = [item.explanation boundingRectWithSize:NSMakeSize(maxBodyW, 120.0)
                                                  options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading)
                                               attributes:@{NSFontAttributeName: self.explanationLabel.font}];
    CGFloat expW = ceil(expRect.size.width);
    CGFloat expH = ceil(expRect.size.height);

    CGFloat cardW = MIN(MAX(MAX(headerW, expW) + padX * 2.0, 152.0), maxBodyW + padX * 2.0);
    CGFloat titleH = ceil(titleSz.height);
    CGFloat cardH = padY + expH + 6.0 + MAX(titleH, badgeH) + padY;

    // Position subviews inside card (bottom-left origin)
    CGFloat topRowY = cardH - padY - MAX(titleH, badgeH);
    if (hasShortcut) {
        self.shortcutBadge.frame = NSMakeRect(cardW - padX - badgeW,
                                              topRowY + floor((MAX(titleH, badgeH) - badgeH) * 0.5),
                                              badgeW,
                                              badgeH);
        self.titleLabel.frame = NSMakeRect(padX,
                                           topRowY + floor((MAX(titleH, badgeH) - titleH) * 0.5),
                                           cardW - padX * 2.0 - badgeW - 8.0,
                                           titleH);
    } else {
        self.titleLabel.frame = NSMakeRect(padX, topRowY, cardW - padX * 2.0, titleH);
    }
    self.explanationLabel.frame = NSMakeRect(padX, padY, cardW - padX * 2.0, expH);

    // Find containing screen visibleFrame
    NSScreen *targetScreen = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    NSPoint center = NSMakePoint(NSMidX(anchor), NSMidY(anchor));
    for (NSScreen *s in [NSScreen screens]) {
        if (NSPointInRect(center, s.frame)) {
            targetScreen = s;
            break;
        }
    }
    NSRect vis = targetScreen != nil ? targetScreen.visibleFrame : NSMakeRect(0, 0, 1440, 900);

    CGFloat x = floor(NSMidX(anchor) - cardW * 0.5);
    x = MIN(MAX(x, NSMinX(vis) + 8.0), NSMaxX(vis) - cardW - 8.0);

    CGFloat y = NSMaxY(anchor) + 8.0;
    if (y + cardH > NSMaxY(vis) - 8.0) {
        y = NSMinY(anchor) - cardH - 8.0;
    }
    y = MIN(MAX(y, NSMinY(vis) + 8.0), NSMaxY(vis) - cardH - 8.0);

    [self.panel setFrame:NSMakeRect(x, y, cardW, cardH) display:YES];
    self.cardView.frame = NSMakeRect(0, 0, cardW, cardH);
    [self.cardView setNeedsDisplay:YES];
    [self.cardView.layer removeAllAnimations];
    if (!instant && ![[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion]) {
        CATransform3D startTransform = CATransform3DIdentity;
        startTransform = CATransform3DTranslate(startTransform, cardW * 0.5, cardH * 0.5, 0.0);
        startTransform = CATransform3DScale(startTransform, 0.97, 0.97, 1.0);
        startTransform = CATransform3DTranslate(startTransform, -cardW * 0.5, -cardH * 0.5, 0.0);

        CABasicAnimation *scaleAnim = [CABasicAnimation animationWithKeyPath:@"transform"];
        scaleAnim.fromValue = [NSValue valueWithCATransform3D:startTransform];
        scaleAnim.toValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];

        CABasicAnimation *fadeAnim = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fadeAnim.fromValue = @(0.0);
        fadeAnim.toValue = @(1.0);

        CAAnimationGroup *group = [CAAnimationGroup animation];
        group.animations = @[scaleAnim, fadeAnim];
        group.duration = 0.14;
        group.timingFunction = [CSTheme easeOutCurve];
        [self.cardView.layer addAnimation:group forKey:@"tooltipEnter"];
    }
    [self.panel orderFrontRegardless];

    self.isTooltipVisible = YES;
    self.lastTooltipShownOrHiddenAt = CFAbsoluteTimeGetCurrent();
    self.visibleTooltipTitle = item.title;
    self.visibleTooltipExplanation = item.explanation;

    [self startBoundsWatcher];
}

- (void)startBoundsWatcher {
    [self.watcherTimer invalidate];
    __weak typeof(self) weakSelf = self;
    NSTimer *watcher = [NSTimer timerWithTimeInterval:0.2 repeats:YES block:^(NSTimer * _Nonnull t) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil || !strongSelf.isTooltipVisible) {
            [t invalidate];
            return;
        }
        if (strongSelf.pendingWindow == nil || !strongSelf.pendingWindow.isVisible) {
            [strongSelf cancelHoverKeepingGrace:YES];
            return;
        }
        if (!strongSelf.isTestingHover && !strongSelf.isPinnedByRightClick) {
            NSPoint mouse = [NSEvent mouseLocation];
            if (!NSPointInRect(mouse, NSInsetRect(strongSelf.pendingAnchorRect, -6.0, -6.0))) {
                [strongSelf cancelHoverKeepingGrace:YES];
            }
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:watcher forMode:NSRunLoopCommonModes];
    self.watcherTimer = watcher;
}

- (void)cancelHover {
    [self cancelHoverKeepingGrace:NO];
}

- (void)cancelHoverKeepingGrace:(BOOL)keepGrace {
    [self.hoverTimer invalidate];
    self.hoverTimer = nil;
    self.pendingView = nil;
    self.pendingItem = nil;
    self.pendingIdentifier = nil;
    self.pendingWindow = nil;
    self.pendingAnchorRect = NSZeroRect;
    self.isTestingHover = NO;
    self.isPinnedByRightClick = NO;
    if (!keepGrace) {
        self.lastTooltipShownOrHiddenAt = 0.0;
    } else if (self.isTooltipVisible) {
        self.lastTooltipShownOrHiddenAt = CFAbsoluteTimeGetCurrent();
    }
    [self hideImmediately];
}

- (void)hideImmediately {
    [self.watcherTimer invalidate];
    self.watcherTimer = nil;
    if (self.isTooltipVisible) {
        self.lastTooltipShownOrHiddenAt = CFAbsoluteTimeGetCurrent();
    }
    self.isTooltipVisible = NO;
    self.isPinnedByRightClick = NO;
    self.visibleTooltipTitle = nil;
    self.visibleTooltipExplanation = nil;
    if (self.panel != nil && self.panel.isVisible) {
        [self.panel orderOut:nil];
    }
}

- (void)simulateHoverOnViewForTesting:(NSView *)view {
    self.lastTooltipShownOrHiddenAt = 0.0;
    CSHoverTooltipItem *item = [self.registeredViews objectForKey:view];
    if (item != nil) {
        [self startHoverForView:view item:item testing:YES];
    }
}

- (BOOL)simulateRightClickOnViewForTesting:(NSView *)view {
    CSHoverTooltipItem *item = [self.registeredViews objectForKey:view];
    if (item == nil) {
        return NO;
    }
    [self showTooltipImmediatelyForView:view item:item pinned:YES];
    return self.isTooltipVisible;
}

- (BOOL)simulateEventAtScreenPointForTesting:(NSPoint)screenPoint
                                    inWindow:(nullable NSWindow *)window
                                  rightClick:(BOOL)rightClick {
    CSHoverTooltipItem *matchedItem = nil;
    NSView *matchedView = [self registeredViewAtScreenPoint:screenPoint
                                                eventWindow:window
                                                    itemOut:&matchedItem];
    if (matchedView == nil || matchedItem == nil) {
        return NO;
    }
    if (rightClick) {
        [self showTooltipImmediatelyForView:matchedView item:matchedItem pinned:YES];
        return self.isTooltipVisible && self.isPinnedByRightClick;
    }
    if (matchedView == self.pendingView && (self.hoverTimer != nil || self.isTooltipVisible)) {
        return YES;
    }
    [self startHoverForView:matchedView item:matchedItem testing:YES];
    return (self.hoverTimer != nil || self.isTooltipVisible);
}

@end
