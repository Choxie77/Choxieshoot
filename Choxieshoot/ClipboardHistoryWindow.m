#import "ClipboardHistoryWindow.h"
#import "CSClipboardHistory.h"
#import "CSControls.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"

static const CGFloat kWidth = 336.0;
static const CGFloat kHeight = 412.0;
static const CGFloat kPad = 12.0;
static const CGFloat kRowHeight = 54.0;
static const CGFloat kRowGap = 5.0;

static NSString *FormatShortAge(NSTimeInterval createdAt) {
    NSTimeInterval diff = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - createdAt);
    if (diff < 60.0) return @"now";
    if (diff < 3600.0) return [NSString stringWithFormat:@"%ldm", (long)(diff / 60.0)];
    if (diff < 86400.0) return [NSString stringWithFormat:@"%ldh", (long)(diff / 3600.0)];
    return [NSString stringWithFormat:@"%ldd", (long)(diff / 86400.0)];
}

#pragma mark - Flipped document view

@interface CSFlippedDocumentView : NSView
@end

@implementation CSFlippedDocumentView
- (BOOL)isFlipped { return YES; }
@end

#pragma mark - Card row view

@interface CSClipboardRowView : NSView
@property (nonatomic, strong) CSClipboardItem *item;
@property (nonatomic, strong, nullable) NSImage *thumbnail;
@property (nonatomic) BOOL selected;
@property (nonatomic) BOOL hovered;
@property (nonatomic, copy, nullable) void (^onHover)(void);
@property (nonatomic, copy, nullable) void (^onCopy)(void);
@property (nonatomic, copy, nullable) void (^onEdit)(void);
@property (nonatomic, copy, nullable) void (^onDelete)(void);
@end

@implementation CSClipboardRowView {
    NSButton *_editBtn;
    NSButton *_deleteBtn;
}

- (instancetype)initWithFrame:(NSRect)frameRect item:(CSClipboardItem *)item {
    if ((self = [super initWithFrame:frameRect])) {
        _item = item;
        self.wantsLayer = YES;
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                            options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                              owner:self userInfo:nil];
        [self addTrackingArea:area];

        if (item.isImageOrVideo) {
            _editBtn = [self actionButtonWithSymbol:@"pencil" tooltip:@"Open in Editor" action:@selector(editClicked:)];
            [self addSubview:_editBtn];
        }
        _deleteBtn = [self actionButtonWithSymbol:@"xmark" tooltip:@"Remove (⌘⌫)" action:@selector(deleteClicked:)];
        [self addSubview:_deleteBtn];
        [self layoutButtons];
        [self updateButtonVisibility];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (NSButton *)actionButtonWithSymbol:(NSString *)symbol tooltip:(NSString *)tip action:(SEL)action {
    NSButton *btn = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 22, 22)];
    btn.bordered = NO;
    btn.bezelStyle = NSBezelStyleInline;
    btn.wantsLayer = YES;
    btn.layer.cornerRadius = 5.0;
    btn.image = [CSTheme symbol:symbol size:10.5 weight:NSFontWeightMedium];
    btn.imagePosition = NSImageOnly;
    btn.toolTip = tip;
    btn.target = self;
    btn.action = action;
    __block NSColor *tint = nil;
    [CSTheme drawForView:self block:^{
        tint = [CSTheme mutedText];
    }];
    btn.contentTintColor = tint ?: [NSColor secondaryLabelColor];
    return btn;
}

- (void)layoutButtons {
    CGFloat w = NSWidth(self.bounds);
    CGFloat y = 8.0;
    CGFloat x = w - 8.0 - 22.0;
    _deleteBtn.frame = NSMakeRect(x, y, 22.0, 22.0);
    if (_editBtn != nil) {
        _editBtn.frame = NSMakeRect(x - 24.0, y, 22.0, 22.0);
    }
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutButtons];
}

- (void)updateButtonVisibility {
    BOOL show = self.hovered;
    _deleteBtn.hidden = !show;
    _editBtn.hidden = !show;
}

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    self.needsDisplay = YES;
}

- (void)setHovered:(BOOL)hovered {
    _hovered = hovered;
    [self updateButtonVisibility];
    self.needsDisplay = YES;
}

- (void)mouseEntered:(NSEvent *)event {
    self.hovered = YES;
    if (self.onHover != nil) {
        self.onHover();
    }
}

- (void)mouseExited:(NSEvent *)event {
    self.hovered = NO;
}

- (void)mouseDown:(NSEvent *)event {
    (void)event;
    if (self.onCopy != nil) {
        self.onCopy();
    }
}

- (void)editClicked:(id)sender { if (self.onEdit) self.onEdit(); }
- (void)deleteClicked:(id)sender { if (self.onDelete) self.onDelete(); }

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    [CSTheme drawForView:self block:^{
        NSRect card = NSInsetRect(self.bounds, 0.5, 0.5);
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:card xRadius:9.0 yRadius:9.0];

        NSColor *accent = [CSTheme accent];
        NSColor *fill = [NSColor colorWithWhite:1.0 alpha:0.045];
        NSColor *border = [NSColor colorWithWhite:1.0 alpha:0.08];
        if (self.selected || self.hovered) {
            fill = [accent colorWithAlphaComponent:self.hovered ? 0.16 : 0.11];
            border = [accent colorWithAlphaComponent:self.hovered ? 0.72 : 0.45];
        }
        [fill setFill];
        [path fill];
        path.lineWidth = (self.selected || self.hovered) ? 1.15 : 0.8;
        [border setStroke];
        [path stroke];

        NSString *age = FormatShortAge(self.item.createdAt);
        NSDictionary *ageAttrs = @{
            NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.0 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: [CSTheme mutedText]
        };
        NSSize ageSize = [age sizeWithAttributes:ageAttrs];
        BOOL showActions = self.hovered;

        if (self.item.isImageOrVideo) {
            // Thumbnail on left
            NSRect thumbRect = NSMakeRect(9.0, 9.0, 46.0, 36.0);
            NSBezierPath *thumbClip = [NSBezierPath bezierPathWithRoundedRect:thumbRect xRadius:6.0 yRadius:6.0];
            [[NSColor colorWithWhite:1.0 alpha:0.06] setFill];
            [thumbClip fill];
            if (self.thumbnail != nil) {
                [NSGraphicsContext saveGraphicsState];
                [thumbClip addClip];
                NSSize src = self.thumbnail.size;
                CGFloat scale = MAX(NSWidth(thumbRect) / MAX(1.0, src.width), NSHeight(thumbRect) / MAX(1.0, src.height));
                NSSize drawSize = NSMakeSize(src.width * scale, src.height * scale);
                NSRect target = NSMakeRect(NSMidX(thumbRect) - drawSize.width * 0.5,
                                           NSMidY(thumbRect) - drawSize.height * 0.5,
                                           drawSize.width, drawSize.height);
                [self.thumbnail drawInRect:target fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
                [NSGraphicsContext restoreGraphicsState];
            } else {
                NSString *sym = self.item.isVideoFile ? @"film" : @"photo";
                NSColor *symColor = self.item.isVideoFile ? [CSTheme videoAccent] : accent;
                NSImage *icon = [CSTheme tintedSymbol:sym pointSize:14.0 weight:NSFontWeightMedium color:symColor];
                if (icon != nil) {
                    [icon drawInRect:NSMakeRect(NSMidX(thumbRect) - icon.size.width * 0.5,
                                                NSMidY(thumbRect) - icon.size.height * 0.5,
                                                icon.size.width, icon.size.height)
                            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
                }
            }
            [[NSColor colorWithWhite:1.0 alpha:0.12] setStroke];
            thumbClip.lineWidth = 0.8;
            [thumbClip stroke];

            CGFloat textX = 64.0;
            CGFloat rightReserve = showActions ? 58.0 : (ageSize.width + 16.0);
            CGFloat textW = MAX(60.0, NSWidth(self.bounds) - textX - rightReserve);

            NSMutableParagraphStyle *trunc = [[NSMutableParagraphStyle alloc] init];
            trunc.lineBreakMode = NSLineBreakByTruncatingTail;

            NSString *title = self.item.previewText.length > 0 ? self.item.previewText
                            : (self.item.isVideoFile ? @"Recording" : @"Screenshot");
            [title drawInRect:NSMakeRect(textX, 11.0, textW, 17.0) withAttributes:@{
                NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium],
                NSForegroundColorAttributeName: [CSTheme text],
                NSParagraphStyleAttributeName: trunc
            }];

            NSString *sub = (self.item.pixelWidth > 0 && self.item.pixelHeight > 0)
                ? [NSString stringWithFormat:@"%lu×%lu · %@", (unsigned long)self.item.pixelWidth, (unsigned long)self.item.pixelHeight, age]
                : (self.item.isVideoFile ? [NSString stringWithFormat:@"Video · %@", age] : age);
            [sub drawInRect:NSMakeRect(textX, 29.0, textW, 14.0) withAttributes:@{
                NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightRegular],
                NSForegroundColorAttributeName: [CSTheme mutedText],
                NSParagraphStyleAttributeName: trunc
            }];

            if (!showActions) {
                [age drawAtPoint:NSMakePoint(NSWidth(self.bounds) - 10.0 - ageSize.width, 13.0) withAttributes:ageAttrs];
            }
        } else {
            // Text items get full readable width with up to 2 clean wrapped lines (centered when 1 line).
            CGFloat textX = 11.0;
            CGFloat rightReserve = showActions ? 36.0 : (ageSize.width + 16.0);
            CGFloat textW = MAX(80.0, NSWidth(self.bounds) - textX - rightReserve);

            NSMutableParagraphStyle *wrap = [[NSMutableParagraphStyle alloc] init];
            wrap.lineBreakMode = NSLineBreakByWordWrapping;
            wrap.lineSpacing = 1.5;
            NSDictionary *textAttrs = @{
                NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium],
                NSForegroundColorAttributeName: [CSTheme text],
                NSParagraphStyleAttributeName: wrap
            };

            NSString *text = [self.item.previewText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (text.length == 0) text = @"Copied text";
            NSRect measured = [text boundingRectWithSize:NSMakeSize(textW, 36.0)
                                                 options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine)
                                              attributes:textAttrs];
            CGFloat drawH = MIN(36.0, MAX(16.0, ceil(NSHeight(measured))));
            CGFloat drawY = floor((NSHeight(self.bounds) - drawH) * 0.5);
            [text drawWithRect:NSMakeRect(textX, drawY, textW, drawH)
                       options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine)
                    attributes:textAttrs];

            if (!showActions) {
                CGFloat ageY = floor((NSHeight(self.bounds) - ageSize.height) * 0.5);
                [age drawAtPoint:NSMakePoint(NSWidth(self.bounds) - 10.0 - ageSize.width, ageY) withAttributes:ageAttrs];
            }
        }
    }];
}

@end

#pragma mark - ClipboardHistoryWindow

@interface ClipboardHistoryWindow () <NSTextFieldDelegate, NSWindowDelegate>
@end

@implementation ClipboardHistoryWindow {
    NSView *_searchContainer;
    NSTextField *_searchField;
    NSButton *_searchClearBtn;
    NSScrollView *_scrollView;
    CSFlippedDocumentView *_docView;
    NSTextField *_emptyLabel;
    CSButton *_enableButton;
    NSButton *_clearButton;

    NSArray<CSClipboardItem *> *_allItems;
    NSArray<CSClipboardItem *> *_filteredItems;
    NSMutableArray<CSClipboardRowView *> *_rowViews;
    NSInteger _selectedIndex;
    id _globalClickMonitor;
}

- (instancetype)init {
    self = [super initWithContentRect:NSMakeRect(0, 0, kWidth, kHeight)
                            styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _allItems = @[];
    _filteredItems = @[];
    _rowViews = [NSMutableArray array];
    _selectedIndex = -1;

    self.title = @"Clipboard";
    self.floatingPanel = YES;
    self.becomesKeyOnlyIfNeeded = NO;
    self.level = NSStatusWindowLevel;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.opaque = NO;
    self.backgroundColor = [NSColor clearColor];
    self.hasShadow = YES;
    self.movableByWindowBackground = YES;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                              NSWindowCollectionBehaviorFullScreenAuxiliary |
                              NSWindowCollectionBehaviorTransient;
    self.delegate = self;

    [self buildUI];
    [self reloadItems];
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }

- (BOOL)isNonActivatingOverlay {
    return (self.styleMask & NSWindowStyleMaskNonactivatingPanel) != 0 &&
           (self.styleMask & NSWindowStyleMaskTitled) == 0;
}

- (NSButton *)headerIconButton:(NSString *)symbol tooltip:(NSString *)tip action:(SEL)action {
    NSButton *btn = [[NSButton alloc] initWithFrame:NSZeroRect];
    btn.bordered = NO;
    btn.bezelStyle = NSBezelStyleInline;
    btn.image = [CSTheme symbol:symbol size:11.5 weight:NSFontWeightMedium];
    btn.imagePosition = NSImageOnly;
    btn.toolTip = tip;
    btn.target = self;
    btn.action = action;
    return btn;
}

- (void)buildUI {
    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, kHeight)];
    content.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    content.wantsLayer = YES;
    content.layer.cornerRadius = 14.0;
    content.layer.masksToBounds = YES;
    content.layer.borderWidth = 1.0;

    __block NSColor *hudBg = nil;
    __block NSColor *hudBorder = nil;
    __block NSColor *accent = nil;
    __block NSColor *text = nil;
    __block NSColor *muted = nil;
    __block NSColor *subtle = nil;
    __block NSColor *ctrlBg = nil;
    __block NSColor *ctrlBorder = nil;
    [CSTheme drawForView:content block:^{
        hudBg = [CSTheme hudSurface];
        hudBorder = [CSTheme hudBorder];
        accent = [CSTheme accent];
        text = [CSTheme text];
        muted = [CSTheme mutedText];
        subtle = [CSTheme subtleBorder];
        ctrlBg = [CSTheme controlSurface];
        ctrlBorder = [CSTheme border];
    }];

    content.layer.backgroundColor = hudBg.CGColor;
    content.layer.borderColor = hudBorder.CGColor;

    CGFloat innerW = kWidth - kPad * 2.0;

    // Slim Header (y: 374..412)
    NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSMakeRect(kPad, 385.0, 16.0, 16.0)];
    iconView.image = [CSTheme tintedSymbol:@"doc.on.clipboard" pointSize:13.0 weight:NSFontWeightSemibold color:accent];
    [content addSubview:iconView];

    NSTextField *title = [CSControls labelWithString:@"Clipboard" size:13.0 weight:NSFontWeightSemibold color:text];
    title.frame = NSMakeRect(kPad + 22.0, 384.0, 120.0, 18.0);
    [content addSubview:title];

    NSButton *closeBtn = [self headerIconButton:@"xmark" tooltip:@"Close (Esc)" action:@selector(closeClicked:)];
    closeBtn.contentTintColor = muted;
    closeBtn.frame = NSMakeRect(kWidth - kPad - 22.0, 382.0, 22.0, 22.0);
    [content addSubview:closeBtn];

    NSButton *settingsBtn = [self headerIconButton:@"gearshape" tooltip:@"Clipboard Settings" action:@selector(settingsClicked:)];
    settingsBtn.contentTintColor = muted;
    settingsBtn.frame = NSMakeRect(NSMinX(closeBtn.frame) - 26.0, 382.0, 22.0, 22.0);
    [content addSubview:settingsBtn];

    _clearButton = [[NSButton alloc] initWithFrame:NSMakeRect(NSMinX(settingsBtn.frame) - 46.0, 383.0, 40.0, 20.0)];
    _clearButton.bordered = NO;
    _clearButton.title = @"Clear";
    _clearButton.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];
    _clearButton.contentTintColor = muted;
    _clearButton.target = self;
    _clearButton.action = @selector(clearClicked:);
    _clearButton.toolTip = @"Clear clipboard history";
    [content addSubview:_clearButton];

    [content addSubview:[CSControls fillViewWithFrame:NSMakeRect(0, 373.0, kWidth, 1.0) color:subtle]];

    // Compact rounded search bar (y: 339..365)
    _searchContainer = [[NSView alloc] initWithFrame:NSMakeRect(kPad, 339.0, innerW, 26.0)];
    _searchContainer.wantsLayer = YES;
    _searchContainer.layer.cornerRadius = CSRadiusSmall;
    _searchContainer.layer.borderWidth = 1.0;
    _searchContainer.layer.backgroundColor = ctrlBg.CGColor;
    _searchContainer.layer.borderColor = ctrlBorder.CGColor;

    NSImageView *searchIcon = [[NSImageView alloc] initWithFrame:NSMakeRect(8.0, 6.0, 13.0, 14.0)];
    searchIcon.image = [CSTheme tintedSymbol:@"magnifyingglass" pointSize:11.0 weight:NSFontWeightMedium color:muted];
    searchIcon.imageScaling = NSImageScaleProportionallyDown;
    [_searchContainer addSubview:searchIcon];

    _searchField = [[NSTextField alloc] initWithFrame:NSMakeRect(24.0, 5.0, innerW - 44.0, 16.0)];
    _searchField.bordered = NO;
    _searchField.drawsBackground = NO;
    _searchField.focusRingType = NSFocusRingTypeNone;
    _searchField.placeholderString = @"Filter…";
    _searchField.font = [NSFont systemFontOfSize:11.5];
    _searchField.textColor = text;
    _searchField.cell.usesSingleLineMode = YES;
    _searchField.cell.scrollable = YES;
    _searchField.delegate = self;
    [_searchField setAccessibilityLabel:@"Filter clipboard history"];
    [_searchContainer addSubview:_searchField];

    _searchClearBtn = [[NSButton alloc] initWithFrame:NSMakeRect(innerW - 21.0, 5.0, 16.0, 16.0)];
    _searchClearBtn.bordered = NO;
    _searchClearBtn.image = [CSTheme tintedSymbol:@"xmark.circle.fill" pointSize:11.0 weight:NSFontWeightMedium color:muted];
    _searchClearBtn.imagePosition = NSImageOnly;
    _searchClearBtn.hidden = YES;
    _searchClearBtn.target = self;
    _searchClearBtn.action = @selector(clearSearchClicked:);
    [_searchContainer addSubview:_searchClearBtn];
    [content addSubview:_searchContainer];

    // Scroll list (y: 28..331)
    _scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(kPad, 28.0, innerW, 303.0)];
    _scrollView.drawsBackground = NO;
    _scrollView.hasVerticalScroller = YES;
    _scrollView.autohidesScrollers = YES;
    _scrollView.borderType = NSNoBorder;
    _docView = [[CSFlippedDocumentView alloc] initWithFrame:NSMakeRect(0, 0, innerW, 303.0)];
    _scrollView.documentView = _docView;
    [content addSubview:_scrollView];

    _emptyLabel = [NSTextField wrappingLabelWithString:@""];
    _emptyLabel.alignment = NSTextAlignmentCenter;
    _emptyLabel.font = [NSFont systemFontOfSize:12.0];
    _emptyLabel.textColor = muted;
    _emptyLabel.selectable = NO;
    _emptyLabel.frame = NSMakeRect(kPad + 20.0, 178.0, innerW - 40.0, 44.0);
    _emptyLabel.hidden = YES;
    [content addSubview:_emptyLabel];

    _enableButton = [CSButton buttonWithTitle:@"Enable Clipboard History" symbol:nil kind:CSButtonKindPrimary
                                       target:self action:@selector(enableClipboard:)];
    _enableButton.frame = NSMakeRect(floor((kWidth - 182.0) * 0.5), 136.0, 182.0, 30.0);
    _enableButton.hidden = YES;
    [content addSubview:_enableButton];

    // Subtle bottom hint (y: 6..22)
    NSTextField *hint = [CSControls labelWithString:@"Click or ↩ to copy · Esc to close"
                                               size:10.0 weight:NSFontWeightMedium color:muted];
    hint.alignment = NSTextAlignmentCenter;
    hint.frame = NSMakeRect(kPad, 7.0, innerW, 14.0);
    [content addSubview:hint];

    self.contentView = content;
}

- (void)showNearCursor {
    NSPoint mouse = [NSEvent mouseLocation];
    NSScreen *screen = nil;
    for (NSScreen *s in [NSScreen screens]) {
        if (NSPointInRect(mouse, s.frame)) { screen = s; break; }
    }
    if (screen == nil) {
        screen = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
    }
    NSRect safe = NSInsetRect(screen.visibleFrame, 12.0, 12.0);
    CGFloat x = mouse.x + 12.0;
    CGFloat y = mouse.y - kHeight - 10.0;
    if (x + kWidth > NSMaxX(safe)) x = NSMaxX(safe) - kWidth;
    if (x < NSMinX(safe)) x = NSMinX(safe);
    if (y < NSMinY(safe)) y = MIN(mouse.y + 12.0, NSMaxY(safe) - kHeight);
    if (y > NSMaxY(safe) - kHeight) y = NSMaxY(safe) - kHeight;
    [self setFrameOrigin:NSMakePoint(floor(x), floor(y))];

    _searchField.stringValue = @"";
    _searchClearBtn.hidden = YES;
    [self reloadItems];
    [self orderFrontRegardless];
    [self makeKeyWindow];
    [self makeFirstResponder:_searchField];
    [self installOutsideClickMonitor];
}

- (void)installOutsideClickMonitor {
    [self removeOutsideClickMonitor];
    if (getenv("CS_TEST_MODE") != NULL) return;
    __weak typeof(self) weakSelf = self;
    _globalClickMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown)
                                                                 handler:^(NSEvent *event) {
        (void)event;
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self.isVisible) return;
        if (!NSPointInRect([NSEvent mouseLocation], self.frame)) {
            [self close];
        }
    }];
}

- (void)removeOutsideClickMonitor {
    if (_globalClickMonitor != nil) {
        [NSEvent removeMonitor:_globalClickMonitor];
        _globalClickMonitor = nil;
    }
}

- (void)focusSearchField {
    [self makeFirstResponder:_searchField];
}

#pragma mark - Data & Filtering

- (void)reloadItems {
    _allItems = [[CSClipboardHistory sharedHistory] items];
    [self applyFilterAndRebuild];
}

- (void)applyFilterAndRebuild {
    BOOL enabled = [CSPrefs boolForKey:CSClipboardEnabledKey];
    NSString *query = [_searchField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;

    NSMutableArray<CSClipboardItem *> *filtered = [NSMutableArray array];
    for (CSClipboardItem *item in _allItems) {
        if (query.length > 0) {
            NSString *hay = [NSString stringWithFormat:@"%@ %@", item.previewText ?: @"", item.sourceApp ?: @""].lowercaseString;
            if (![hay containsString:query]) continue;
        }
        [filtered addObject:item];
    }
    _filteredItems = filtered;

    for (NSView *sub in [_docView.subviews copy]) {
        [sub removeFromSuperview];
    }
    [_rowViews removeAllObjects];

    CGFloat innerW = NSWidth(_scrollView.bounds);
    CGFloat rowW = innerW - 2.0;
    if (!enabled) {
        _scrollView.hidden = YES;
        _emptyLabel.hidden = NO;
        _emptyLabel.stringValue = @"Clipboard history is paused. Enable it to save recent copies locally.";
        _enableButton.hidden = NO;
        _selectedIndex = -1;
    } else if (_filteredItems.count == 0) {
        _scrollView.hidden = YES;
        _emptyLabel.hidden = NO;
        _emptyLabel.stringValue = _allItems.count > 0
            ? @"No matching items."
            : @"Nothing copied yet.\nCopy text or screenshots anytime.";
        _enableButton.hidden = YES;
        _selectedIndex = -1;
    } else {
        _scrollView.hidden = NO;
        _emptyLabel.hidden = YES;
        _enableButton.hidden = YES;
        CGFloat totalH = MAX(NSHeight(_scrollView.bounds),
                             _filteredItems.count * (kRowHeight + kRowGap));
        _docView.frame = NSMakeRect(0, 0, innerW, totalH);
        CSClipboardHistory *history = [CSClipboardHistory sharedHistory];
        for (NSUInteger i = 0; i < _filteredItems.count; i++) {
            CSClipboardItem *item = _filteredItems[i];
            NSRect rowFrame = NSMakeRect(0, i * (kRowHeight + kRowGap), rowW, kRowHeight);
            CSClipboardRowView *row = [[CSClipboardRowView alloc] initWithFrame:rowFrame item:item];
            if (item.thumbFilename.length > 0) {
                row.thumbnail = [history loadThumbnailForItem:item];
            }
            __weak typeof(self) weakSelf = self;
            NSInteger idx = (NSInteger)i;
            row.onHover = ^{ [weakSelf selectRowAtIndex:idx scrollToVisible:NO]; };
            row.onCopy = ^{ [weakSelf copyItemAtIndex:idx]; };
            row.onEdit = ^{ [weakSelf editItemAtIndex:idx]; };
            row.onDelete = ^{ [weakSelf deleteItemAtIndex:idx]; };
            [_docView addSubview:row];
            [_rowViews addObject:row];
        }
        [self selectRowAtIndex:MIN(MAX(0, _selectedIndex), (NSInteger)_filteredItems.count - 1) scrollToVisible:NO];
    }

    _clearButton.enabled = _allItems.count > 0;
}

- (void)selectRowAtIndex:(NSInteger)index scrollToVisible:(BOOL)scroll {
    if (_filteredItems.count == 0) {
        _selectedIndex = -1;
        return;
    }
    _selectedIndex = MAX(0, MIN(index, (NSInteger)_filteredItems.count - 1));
    for (NSUInteger i = 0; i < _rowViews.count; i++) {
        _rowViews[i].selected = ((NSInteger)i == _selectedIndex);
    }
    if (scroll && _selectedIndex >= 0 && (NSUInteger)_selectedIndex < _rowViews.count) {
        [_rowViews[(NSUInteger)_selectedIndex] scrollRectToVisible:_rowViews[(NSUInteger)_selectedIndex].bounds];
    }
}

#pragma mark - Actions

- (void)copyItemAtIndex:(NSInteger)index {
    if (index < 0 || (NSUInteger)index >= _filteredItems.count) return;
    CSClipboardItem *item = _filteredItems[(NSUInteger)index];
    if ([[CSClipboardHistory sharedHistory] copyItemToPasteboard:item]) {
        void (^cb)(void) = self.onCopiedItem;
        [self close];
        if (cb != nil) {
            cb();
        }
    }
}

- (void)editItemAtIndex:(NSInteger)index {
    if (index < 0 || (NSUInteger)index >= _filteredItems.count) return;
    CSClipboardItem *item = _filteredItems[(NSUInteger)index];
    if (!item.isImageOrVideo) return;
    if (item.isVideoFile && item.filePath.length > 0) {
        NSURL *url = [NSURL fileURLWithPath:item.filePath];
        void (^cb)(NSURL *) = self.onOpenVideoInEditor;
        [self close];
        if (cb != nil) cb(url);
        return;
    }
    NSImage *img = [[CSClipboardHistory sharedHistory] loadFullImageForItem:item];
    if (img != nil) {
        NSString *title = item.previewText.length > 0 ? item.previewText : @"Clipboard Image";
        void (^cb)(NSImage *, NSString *) = self.onOpenImageInEditor;
        [self close];
        if (cb != nil) cb(img, title);
    }
}

- (void)deleteItemAtIndex:(NSInteger)index {
    if (index < 0 || (NSUInteger)index >= _filteredItems.count) return;
    CSClipboardItem *item = _filteredItems[(NSUInteger)index];
    [[CSClipboardHistory sharedHistory] removeItemWithID:item.itemID];
    [self reloadItems];
}

- (void)enableClipboard:(id)sender {
    (void)sender;
    [CSPrefs setBool:YES forKey:CSClipboardEnabledKey];
    [[CSClipboardHistory sharedHistory] applySettings];
    [self reloadItems];
}

- (void)clearClicked:(id)sender {
    (void)sender;
    [[CSClipboardHistory sharedHistory] clearAll];
    [self reloadItems];
}

- (void)clearSearchClicked:(id)sender {
    (void)sender;
    _searchField.stringValue = @"";
    _searchClearBtn.hidden = YES;
    _selectedIndex = 0;
    [self applyFilterAndRebuild];
}

- (void)settingsClicked:(id)sender {
    (void)sender;
    void (^cb)(void) = self.onOpenSettings;
    [self close];
    if (cb != nil) cb();
}

- (void)closeClicked:(id)sender {
    (void)sender;
    [self close];
}

#pragma mark - Search & Keyboard

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object == _searchField) {
        _searchClearBtn.hidden = (_searchField.stringValue.length == 0);
        _selectedIndex = 0;
        [self applyFilterAndRebuild];
    }
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    (void)control; (void)textView;
    if (commandSelector == @selector(moveDown:)) {
        [self selectRowAtIndex:_selectedIndex + 1 scrollToVisible:YES];
        return YES;
    }
    if (commandSelector == @selector(moveUp:)) {
        [self selectRowAtIndex:_selectedIndex - 1 scrollToVisible:YES];
        return YES;
    }
    if (commandSelector == @selector(insertNewline:)) {
        [self copyItemAtIndex:_selectedIndex];
        return YES;
    }
    if (commandSelector == @selector(cancelOperation:)) {
        [self close];
        return YES;
    }
    return NO;
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown) {
        if (event.keyCode == 53) {
            [self close];
            return YES;
        }
        if (event.modifierFlags & NSEventModifierFlagCommand) {
            NSString *key = event.charactersIgnoringModifiers.lowercaseString;
            if (key.length == 1) {
                unichar ch = [key characterAtIndex:0];
                if (ch >= '1' && ch <= '9') {
                    NSInteger idx = (NSInteger)(ch - '1');
                    if (idx < (NSInteger)_filteredItems.count) {
                        [self copyItemAtIndex:idx];
                        return YES;
                    }
                }
            }
            if (event.keyCode == 51 || event.keyCode == 117) {
                [self deleteItemAtIndex:_selectedIndex];
                return YES;
            }
            if ([key isEqualToString:@"w"]) {
                [self close];
                return YES;
            }
        }
    }
    return [super performKeyEquivalent:event];
}

- (void)cancelOperation:(id)sender { (void)sender; [self close]; }

- (void)close {
    [self removeOutsideClickMonitor];
    for (NSView *sub in [_docView.subviews copy]) {
        [sub removeFromSuperview];
    }
    [_rowViews removeAllObjects];
    [super close];
    if (self.onClose != nil) {
        self.onClose();
    }
}

- (void)dealloc {
    [self removeOutsideClickMonitor];
}

@end
