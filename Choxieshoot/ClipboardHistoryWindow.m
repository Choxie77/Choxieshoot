#import "ClipboardHistoryWindow.h"
#import "CSClipboardHistory.h"
#import "CSControls.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"

static const CGFloat kWidth = 440.0;
static const CGFloat kHeight = 480.0;
static const CGFloat kPad = 14.0;
static const CGFloat kRowHeight = 58.0;
static const CGFloat kRowGap = 6.0;

static NSString *FormatRelativeTime(NSTimeInterval createdAt) {
    NSTimeInterval diff = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - createdAt);
    if (diff < 60.0) return @"Just now";
    if (diff < 3600.0) return [NSString stringWithFormat:@"%ldm ago", (long)(diff / 60.0)];
    if (diff < 86400.0) return [NSString stringWithFormat:@"%ldh ago", (long)(diff / 3600.0)];
    return [NSString stringWithFormat:@"%ldd ago", (long)(diff / 86400.0)];
}

static NSString *FormatBytesShort(unsigned long long bytes) {
    if (bytes < 1024ULL) return [NSString stringWithFormat:@"%llu B", bytes];
    if (bytes < 1024ULL * 1024ULL) return [NSString stringWithFormat:@"%.0f KB", (double)bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1f MB", (double)bytes / (1024.0 * 1024.0)];
}

#pragma mark - Flipped document view

@interface CSFlippedDocumentView : NSView
@end

@implementation CSFlippedDocumentView
- (BOOL)isFlipped { return YES; }
@end

#pragma mark - Row view

@interface CSClipboardRowView : NSView
@property (nonatomic, strong) CSClipboardItem *item;
@property (nonatomic, strong, nullable) NSImage *thumbnail;
@property (nonatomic) BOOL selected;
@property (nonatomic) BOOL hovered;
@property (nonatomic, copy, nullable) void (^onSelect)(void);
@property (nonatomic, copy, nullable) void (^onCopy)(void);
@property (nonatomic, copy, nullable) void (^onSave)(void);
@property (nonatomic, copy, nullable) void (^onEdit)(void);
@property (nonatomic, copy, nullable) void (^onDelete)(void);
@end

@implementation CSClipboardRowView {
    NSButton *_saveBtn;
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
            _saveBtn = [self actionButtonWithSymbol:@"bookmark" tooltip:@"Save to Library (⌘L)" action:@selector(saveClicked:)];
            _editBtn = [self actionButtonWithSymbol:@"pencil" tooltip:@"Open in Editor (⌘E)" action:@selector(editClicked:)];
            [self addSubview:_saveBtn];
            [self addSubview:_editBtn];
        }
        _deleteBtn = [self actionButtonWithSymbol:@"trash" tooltip:@"Delete (⌘⌫)" action:@selector(deleteClicked:)];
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
    NSButton *btn = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 24, 24)];
    btn.bordered = NO;
    btn.bezelStyle = NSBezelStyleInline;
    btn.wantsLayer = YES;
    btn.layer.cornerRadius = 6.0;
    btn.image = [CSTheme symbol:symbol size:11.5 weight:NSFontWeightMedium];
    btn.imagePosition = NSImageOnly;
    btn.toolTip = tip;
    btn.target = self;
    btn.action = action;
    btn.contentTintColor = [CSTheme mutedText];
    return btn;
}

- (void)layoutButtons {
    CGFloat w = NSWidth(self.bounds);
    CGFloat y = floor((NSHeight(self.bounds) - 24.0) / 2.0);
    CGFloat x = w - 10.0 - 24.0;
    _deleteBtn.frame = NSMakeRect(x, y, 24.0, 24.0);
    x -= 28.0;
    if (_editBtn != nil) {
        _editBtn.frame = NSMakeRect(x, y, 24.0, 24.0);
        x -= 28.0;
    }
    if (_saveBtn != nil) {
        _saveBtn.frame = NSMakeRect(x, y, 24.0, 24.0);
    }
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutButtons];
}

- (void)updateButtonVisibility {
    BOOL show = self.selected || self.hovered;
    _deleteBtn.hidden = !show;
    _editBtn.hidden = !show;
    _saveBtn.hidden = !show;
}

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    [self updateButtonVisibility];
    self.needsDisplay = YES;
}

- (void)setHovered:(BOOL)hovered {
    _hovered = hovered;
    [self updateButtonVisibility];
    self.needsDisplay = YES;
}

- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NO; }

- (void)mouseDown:(NSEvent *)event {
    if (self.onSelect != nil) {
        self.onSelect();
    }
    if (event.clickCount >= 2 && self.onCopy != nil) {
        self.onCopy();
    }
}

- (void)saveClicked:(id)sender { if (self.onSave) self.onSave(); }
- (void)editClicked:(id)sender { if (self.onEdit) self.onEdit(); }
- (void)deleteClicked:(id)sender { if (self.onDelete) self.onDelete(); }

- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{
        BOOL dark = [CSTheme isDark];
        NSRect card = NSInsetRect(self.bounds, 0.5, 0.5);
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:card xRadius:10.0 yRadius:10.0];

        NSColor *fill = [CSTheme elevatedSurface];
        NSColor *border = [CSTheme subtleBorder];
        if (self.selected) {
            fill = dark ? [[CSTheme accent] colorWithAlphaComponent:0.14] : [[CSTheme accent] colorWithAlphaComponent:0.09];
            border = [[CSTheme accent] colorWithAlphaComponent:0.65];
        } else if (self.hovered) {
            fill = [CSTheme hoverBackground];
            border = [CSTheme border];
        }
        [fill setFill];
        [path fill];
        path.lineWidth = self.selected ? 1.2 : 1.0;
        [border setStroke];
        [path stroke];

        // Leading thumbnail or type icon badge
        NSRect thumbRect = NSMakeRect(10.0, 10.0, 52.0, 38.0);
        NSBezierPath *thumbClip = [NSBezierPath bezierPathWithRoundedRect:thumbRect xRadius:6.0 yRadius:6.0];
        [[CSTheme pillSurface] setFill];
        [thumbClip fill];
        if (self.thumbnail != nil) {
            [NSGraphicsContext saveGraphicsState];
            [thumbClip addClip];
            NSSize src = self.thumbnail.size;
            CGFloat scale = MAX(NSWidth(thumbRect) / MAX(1.0, src.width), NSHeight(thumbRect) / MAX(1.0, src.height));
            NSSize drawSize = NSMakeSize(src.width * scale, src.height * scale);
            NSRect target = NSMakeRect(NSMidX(thumbRect) - drawSize.width / 2.0,
                                       NSMidY(thumbRect) - drawSize.height / 2.0,
                                       drawSize.width, drawSize.height);
            [self.thumbnail drawInRect:target fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
            [NSGraphicsContext restoreGraphicsState];
        } else {
            NSString *sym = self.item.isVideoFile ? @"film" : (self.item.kind == CSClipboardItemKindImage ? @"photo" : @"text.alignleft");
            NSColor *symColor = self.item.isVideoFile ? [CSTheme videoAccent] : (self.item.kind == CSClipboardItemKindImage ? [CSTheme accent] : [CSTheme mutedText]);
            NSImage *icon = [CSTheme tintedSymbol:sym pointSize:16.0 weight:NSFontWeightMedium color:symColor];
            if (icon != nil) {
                [icon drawInRect:NSMakeRect(NSMidX(thumbRect) - icon.size.width / 2.0,
                                            NSMidY(thumbRect) - icon.size.height / 2.0,
                                            icon.size.width, icon.size.height)
                        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
            }
        }
        [[CSTheme subtleBorder] setStroke];
        thumbClip.lineWidth = 1.0;
        [thumbClip stroke];

        // Text metadata
        BOOL showActions = self.selected || self.hovered;
        CGFloat rightReserve = showActions ? (self.item.isImageOrVideo ? 98.0 : 42.0) : 14.0;
        CGFloat textX = 72.0;
        CGFloat textW = MAX(60.0, NSWidth(self.bounds) - textX - rightReserve);

        NSMutableParagraphStyle *trunc = [[NSMutableParagraphStyle alloc] init];
        trunc.lineBreakMode = NSLineBreakByTruncatingTail;

        NSString *title = self.item.previewText.length > 0 ? self.item.previewText : @"Copied item";
        [title drawInRect:NSMakeRect(textX, 12.0, textW, 17.0) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: [CSTheme text],
            NSParagraphStyleAttributeName: trunc
        }];

        NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithObject:FormatRelativeTime(self.item.createdAt)];
        if (self.item.sourceApp.length > 0) [parts addObject:self.item.sourceApp];
        if (self.item.pixelWidth > 0 && self.item.pixelHeight > 0) {
            [parts addObject:[NSString stringWithFormat:@"%lu×%lu", (unsigned long)self.item.pixelWidth, (unsigned long)self.item.pixelHeight]];
        } else if (self.item.byteSize > 0) {
            [parts addObject:FormatBytesShort(self.item.byteSize)];
        }
        NSString *meta = [parts componentsJoinedByString:@" · "];
        [meta drawInRect:NSMakeRect(textX, 31.0, textW, 15.0) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:11.0 weight:NSFontWeightRegular],
            NSForegroundColorAttributeName: [CSTheme mutedText],
            NSParagraphStyleAttributeName: trunc
        }];
    }];
}

@end

#pragma mark - ClipboardHistoryWindow

@interface ClipboardHistoryWindow () <NSTextFieldDelegate, NSWindowDelegate>
@end

@implementation ClipboardHistoryWindow {
    NSTextField *_retentionBadge;
    NSTextField *_searchField;
    CSSegments *_filterSegments;
    NSScrollView *_scrollView;
    CSFlippedDocumentView *_docView;
    NSTextField *_emptyLabel;
    CSButton *_enableButton;
    NSTextField *_summaryLabel;
    CSButton *_clearButton;
    CSButton *_settingsButton;

    NSInteger _filterIndex; // 0 All, 1 Images, 2 Text
    NSArray<CSClipboardItem *> *_allItems;
    NSArray<CSClipboardItem *> *_filteredItems;
    NSMutableArray<CSClipboardRowView *> *_rowViews;
    NSInteger _selectedIndex;
}

- (instancetype)init {
    self = [super initWithContentRect:NSMakeRect(0, 0, kWidth, kHeight)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView)
                              backing:NSBackingStoreBuffered defer:NO];
    if (self == nil) {
        return nil;
    }
    _allItems = @[];
    _filteredItems = @[];
    _rowViews = [NSMutableArray array];
    _selectedIndex = -1;

    self.title = @"Clipboard History";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.floatingPanel = YES;
    self.level = NSFloatingWindowLevel;
    self.hidesOnDeactivate = NO;
    self.releasedWhenClosed = NO;
    self.movableByWindowBackground = YES;
    self.backgroundColor = [CSTheme surface];
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.delegate = self;

    [self buildUI];
    [self reloadItems];
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }

- (void)buildUI {
    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, kHeight)];
    CGFloat innerW = kWidth - kPad * 2.0;

    // Header (y: 438..480)
    NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSMakeRect(76.0, 449.0, 18.0, 18.0)];
    iconView.image = [CSTheme tintedSymbol:@"doc.on.clipboard" pointSize:14.0 weight:NSFontWeightSemibold color:[CSTheme accent]];
    [content addSubview:iconView];

    NSTextField *title = [CSControls labelWithString:@"Clipboard History" size:13.5 weight:NSFontWeightSemibold color:[CSTheme text]];
    title.frame = NSMakeRect(100.0, 449.0, 200.0, 18.0);
    [content addSubview:title];

    _retentionBadge = [CSControls labelWithString:@"" size:10.5 weight:NSFontWeightSemibold color:[CSTheme accent]];
    _retentionBadge.alignment = NSTextAlignmentCenter;
    _retentionBadge.wantsLayer = YES;
    _retentionBadge.layer.cornerRadius = 5.0;
    _retentionBadge.layer.backgroundColor = [CSTheme selectedToolBackground].CGColor;
    _retentionBadge.frame = NSMakeRect(kWidth - kPad - 58.0, 448.0, 58.0, 20.0);
    [content addSubview:_retentionBadge];

    [content addSubview:[CSControls fillViewWithFrame:NSMakeRect(0, 438.0, kWidth, 1.0) color:[CSTheme subtleBorder]]];

    // Search + Filter strip (y: 396..424)
    _searchField = [[NSTextField alloc] initWithFrame:NSMakeRect(kPad, 396.0, 224.0, 28.0)];
    _searchField.placeholderString = @"Search copies…";
    _searchField.font = [NSFont systemFontOfSize:12.5];
    _searchField.bezelStyle = NSTextFieldRoundedBezel;
    _searchField.focusRingType = NSFocusRingTypeExterior;
    _searchField.delegate = self;
    [_searchField setAccessibilityLabel:@"Search clipboard history"];
    [content addSubview:_searchField];

    _filterSegments = [[CSSegments alloc] initWithFrame:NSMakeRect(kPad + 234.0, 396.0, innerW - 234.0, 28.0)];
    _filterSegments.labels = @[@"All", @"Images", @"Text"];
    _filterSegments.selectedIndex = 0;
    __weak typeof(self) weakSelf = self;
    _filterSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        self->_filterIndex = index;
        [self applyFilterAndRebuild];
    };
    [content addSubview:_filterSegments];

    // Scroll list (y: 50..384)
    _scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(kPad, 50.0, innerW, 334.0)];
    _scrollView.drawsBackground = NO;
    _scrollView.hasVerticalScroller = YES;
    _scrollView.autohidesScrollers = YES;
    _scrollView.borderType = NSNoBorder;
    _docView = [[CSFlippedDocumentView alloc] initWithFrame:NSMakeRect(0, 0, innerW, 334.0)];
    _scrollView.documentView = _docView;
    [content addSubview:_scrollView];

    _emptyLabel = [NSTextField wrappingLabelWithString:@""];
    _emptyLabel.alignment = NSTextAlignmentCenter;
    _emptyLabel.font = [NSFont systemFontOfSize:12.5];
    _emptyLabel.textColor = [CSTheme mutedText];
    _emptyLabel.selectable = NO;
    _emptyLabel.frame = NSMakeRect(kPad + 28.0, 200.0, innerW - 56.0, 44.0);
    _emptyLabel.hidden = YES;
    [content addSubview:_emptyLabel];

    _enableButton = [CSButton buttonWithTitle:@"Enable Clipboard History" symbol:nil kind:CSButtonKindPrimary
                                       target:self action:@selector(enableClipboard:)];
    _enableButton.frame = NSMakeRect(floor((kWidth - 188.0) / 2.0), 156.0, 188.0, 30.0);
    _enableButton.hidden = YES;
    [content addSubview:_enableButton];

    // Footer (y: 0..42)
    [content addSubview:[CSControls fillViewWithFrame:NSMakeRect(0, 42.0, kWidth, 1.0) color:[CSTheme subtleBorder]]];

    _summaryLabel = [CSControls labelWithString:@"" size:11.0 weight:NSFontWeightRegular color:[CSTheme mutedText]];
    _summaryLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.0 weight:NSFontWeightRegular];
    _summaryLabel.frame = NSMakeRect(kPad, 13.0, 224.0, 16.0);
    [content addSubview:_summaryLabel];

    _settingsButton = [CSButton buttonWithTitle:@"Settings" symbol:@"gearshape" kind:CSButtonKindGhost
                                         target:self action:@selector(settingsClicked:)];
    CGFloat sw = [_settingsButton fittingWidth];
    _settingsButton.frame = NSMakeRect(kWidth - kPad - sw, 7.0, sw, 28.0);
    [content addSubview:_settingsButton];

    _clearButton = [CSButton buttonWithTitle:@"Clear" symbol:@"trash" kind:CSButtonKindPlain
                                      target:self action:@selector(clearClicked:)];
    CGFloat cw = [_clearButton fittingWidth];
    _clearButton.frame = NSMakeRect(NSMinX(_settingsButton.frame) - 8.0 - cw, 7.0, cw, 28.0);
    [content addSubview:_clearButton];

    self.contentView = content;
}

- (void)focusSearchField {
    [self makeFirstResponder:_searchField];
}

#pragma mark - Data & Filtering

- (void)reloadItems {
    _allItems = [[CSClipboardHistory sharedHistory] items];
    NSInteger retention = [CSPrefs integerForKey:CSClipboardRetentionMinutesKey];
    _retentionBadge.stringValue = [CSClipboardHistory shortLabelForRetentionMinutes:retention];
    [self applyFilterAndRebuild];
}

- (void)applyFilterAndRebuild {
    BOOL enabled = [CSPrefs boolForKey:CSClipboardEnabledKey];
    NSString *query = [_searchField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;

    NSMutableArray<CSClipboardItem *> *filtered = [NSMutableArray array];
    for (CSClipboardItem *item in _allItems) {
        if (_filterIndex == 1 && !item.isImageOrVideo) continue;
        if (_filterIndex == 2 && item.kind != CSClipboardItemKindText) continue;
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
        _emptyLabel.stringValue = @"Clipboard history is paused. Enable it to save recent copies locally with automatic expiration.";
        _enableButton.hidden = NO;
        _selectedIndex = -1;
    } else if (_filteredItems.count == 0) {
        _scrollView.hidden = YES;
        _emptyLabel.hidden = NO;
        _emptyLabel.stringValue = _allItems.count > 0
            ? @"No matching items."
            : @"Nothing copied yet. Copy text, screenshots, or videos and press ⌃⇧V anytime.";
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
            row.onSelect = ^{ [weakSelf selectRowAtIndex:idx]; };
            row.onCopy = ^{ [weakSelf copyItemAtIndex:idx]; };
            row.onSave = ^{ [weakSelf saveItemAtIndex:idx]; };
            row.onEdit = ^{ [weakSelf editItemAtIndex:idx]; };
            row.onDelete = ^{ [weakSelf deleteItemAtIndex:idx]; };
            [_docView addSubview:row];
            [_rowViews addObject:row];
        }
        [self selectRowAtIndex:MIN(MAX(0, _selectedIndex), (NSInteger)_filteredItems.count - 1)];
    }

    NSInteger maxItems = MAX(5, [CSPrefs integerForKey:CSClipboardMaxItemsKey]);
    unsigned long long bytes = [[CSClipboardHistory sharedHistory] totalDiskBytes];
    NSInteger retention = [CSPrefs integerForKey:CSClipboardRetentionMinutesKey];
    _summaryLabel.stringValue = [NSString stringWithFormat:@"%lu / %ld · %@ · %@",
                                 (unsigned long)_allItems.count, (long)maxItems,
                                 FormatBytesShort(bytes),
                                 [CSClipboardHistory shortLabelForRetentionMinutes:retention]];
    _clearButton.enabled = _allItems.count > 0;
}

- (void)selectRowAtIndex:(NSInteger)index {
    if (_filteredItems.count == 0) {
        _selectedIndex = -1;
        return;
    }
    _selectedIndex = MAX(0, MIN(index, (NSInteger)_filteredItems.count - 1));
    for (NSUInteger i = 0; i < _rowViews.count; i++) {
        _rowViews[i].selected = ((NSInteger)i == _selectedIndex);
    }
    if (_selectedIndex >= 0 && (NSUInteger)_selectedIndex < _rowViews.count) {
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

- (void)saveItemAtIndex:(NSInteger)index {
    if (index < 0 || (NSUInteger)index >= _filteredItems.count) return;
    CSClipboardItem *item = _filteredItems[(NSUInteger)index];
    if (!item.isImageOrVideo) return;
    NSError *err = nil;
    NSString *sessionID = [[CSClipboardHistory sharedHistory] saveItemToLibrary:item error:&err];
    if (sessionID != nil) {
        [CSControls showToast:@"Saved to Library" inView:self.contentView bottom:54.0 duration:1.8];
    } else {
        [CSControls showToast:err.localizedDescription ?: @"Could not save to Library" inView:self.contentView bottom:54.0 duration:2.2];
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
    [CSPrefs setBool:YES forKey:CSClipboardEnabledKey];
    [[CSClipboardHistory sharedHistory] applySettings];
    [self reloadItems];
}

- (void)clearClicked:(id)sender {
    [[CSClipboardHistory sharedHistory] clearAll];
    [self reloadItems];
}

- (void)settingsClicked:(id)sender {
    void (^cb)(void) = self.onOpenSettings;
    [self close];
    if (cb != nil) cb();
}

#pragma mark - Search & Keyboard

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object == _searchField) {
        _selectedIndex = 0;
        [self applyFilterAndRebuild];
    }
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    if (commandSelector == @selector(moveDown:)) {
        [self selectRowAtIndex:_selectedIndex + 1];
        return YES;
    }
    if (commandSelector == @selector(moveUp:)) {
        [self selectRowAtIndex:_selectedIndex - 1];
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
            if ([key isEqualToString:@"l"]) {
                [self saveItemAtIndex:_selectedIndex];
                return YES;
            }
            if ([key isEqualToString:@"e"]) {
                [self editItemAtIndex:_selectedIndex];
                return YES;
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

- (void)cancelOperation:(id)sender { [self close]; }

- (void)close {
    // Release thumbnails immediately when hidden so idle RAM stays minimal.
    for (NSView *sub in [_docView.subviews copy]) {
        [sub removeFromSuperview];
    }
    [_rowViews removeAllObjects];
    [super close];
    if (self.onClose != nil) {
        self.onClose();
    }
}

@end
