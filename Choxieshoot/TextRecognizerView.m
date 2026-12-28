#import "TextRecognizerView.h"
#import "CSTheme.h"
#import "CSControls.h"
#import "ChoxieshootPreferences.h"

@interface TextRecognizerView () <NSTextViewDelegate, NSTextFieldDelegate>

@property (nonatomic, strong, nullable, readwrite) CSTextRecognitionResult *result;
@property (nonatomic, copy) NSIndexSet *selectedIndexes;
@property (nonatomic, readwrite) CSOCRFormatMode formatMode;
@property (nonatomic, readwrite) CSOCRExtractFilter extractFilter;
@property (nonatomic, readwrite) CSOCRCaseTransform caseTransform;

@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *statusLabel;
@property (nonatomic, strong) NSView *headerDivider;
@property (nonatomic, strong) NSButton *closeButton;

@property (nonatomic, strong) CSSegments *formatSegments;
@property (nonatomic, strong) CSSegments *filterSegments;
@property (nonatomic, strong) NSView *searchContainer;
@property (nonatomic, strong) NSImageView *searchIcon;
@property (nonatomic, strong) NSTextField *searchField;
@property (nonatomic, strong) NSButton *searchClearButton;
@property (nonatomic, strong) CSButton *selectAllButton;
@property (nonatomic, strong) CSButton *invertButton;
@property (nonatomic, strong) CSButton *clearButton;
@property (nonatomic, strong) CSPopUp *casePopUp;

@property (nonatomic, strong) NSView *barcodeBar;
@property (nonatomic, strong) NSTextField *barcodeLabel;
@property (nonatomic, strong) CSButton *barcodeCopyButton;
@property (nonatomic, strong) CSButton *openBarcodeButton;

@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) NSTextView *textView;

@property (nonatomic, strong) NSTextField *autoCopyLabel;
@property (nonatomic, strong) CSToggle *autoCopyToggle;
@property (nonatomic, strong) NSTextField *closeAfterLabel;
@property (nonatomic, strong) CSToggle *closeAfterToggle;

@property (nonatomic, strong) CSButton *selectionCopyButton;
@property (nonatomic, strong) CSButton *appendButton;
@property (nonatomic, strong) CSButton *allCopyButton;
@property (nonatomic, strong) CSButton *moreButton;

@property (nonatomic) BOOL draggingHeader;
@property (nonatomic) BOOL draggingChildWindow;
@property (nonatomic) NSPoint dragStartInSuperview;
@property (nonatomic) NSPoint initialOrigin;

@end

@implementation TextRecognizerView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        _selectedIndexes = [NSIndexSet indexSet];
        _formatMode = (CSOCRFormatMode)[CSPrefs integerForKey:CSOCRFormatModeKey];
        _extractFilter = CSOCRExtractFilterAll;
        _caseTransform = CSOCRCaseTransformOriginal;
        _expanded = NO;
        [self build];
    }
    return self;
}

- (void)build {
    self.wantsLayer = YES;
    self.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
    self.layer.cornerRadius = CSRadiusLarge;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [CSTheme border].CGColor;
    self.layer.masksToBounds = YES;

    __weak typeof(self) weakSelf = self;

    self.titleLabel = [NSTextField labelWithString:@"Text & QR"];
    self.titleLabel.font = [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold];
    self.titleLabel.textColor = [CSTheme text];
    [self addSubview:self.titleLabel];

    self.statusLabel = [NSTextField labelWithString:@"No text"];
    self.statusLabel.font = [NSFont monospacedDigitSystemFontOfSize:10.0 weight:NSFontWeightMedium];
    self.statusLabel.textColor = [CSTheme mutedText];
    self.statusLabel.alignment = NSTextAlignmentRight;
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:self.statusLabel];

    self.headerDivider = [[NSView alloc] initWithFrame:NSZeroRect];
    self.headerDivider.wantsLayer = YES;
    self.headerDivider.layer.backgroundColor = [CSTheme subtleBorder].CGColor;
    [self addSubview:self.headerDivider];

    self.closeButton = [[NSButton alloc] initWithFrame:NSZeroRect];
    self.closeButton.bordered = NO;
    self.closeButton.bezelStyle = NSBezelStyleInline;
    NSImage *closeImage = [NSImage imageWithSystemSymbolName:@"xmark" accessibilityDescription:@"Close Text Recognizer"];
    if (closeImage != nil) {
        self.closeButton.image = closeImage;
        self.closeButton.imagePosition = NSImageOnly;
    } else {
        self.closeButton.title = @"×";
    }
    self.closeButton.contentTintColor = [CSTheme mutedText];
    self.closeButton.toolTip = @"Close Text Recognizer (Esc)";
    self.closeButton.target = self;
    self.closeButton.action = @selector(closeClicked:);
    [self addSubview:self.closeButton];

    // Formatting mode bar
    self.formatSegments = [[CSSegments alloc] initWithFrame:NSZeroRect];
    self.formatSegments.labels = @[@"Lines", @"Single", @"Paragraph", @"Clean"];
    self.formatSegments.selectedIndex = MAX(0, MIN(3, (NSInteger)self.formatMode));
    self.formatSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        self.formatMode = (CSOCRFormatMode)index;
        [CSPrefs setInteger:index forKey:CSOCRFormatModeKey];
        [self rebuildPreviewText];
    };
    [self addSubview:self.formatSegments];

    // Smart extract filter bar
    self.filterSegments = [[CSSegments alloc] initWithFrame:NSZeroRect];
    self.filterSegments.labels = @[@"All", @"Links", @"Emails", @"Numbers"];
    self.filterSegments.selectedIndex = 0;
    self.filterSegments.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        self.extractFilter = (CSOCRExtractFilter)index;
        [self syncCanvasHighlights];
        [self rebuildPreviewText];
    };
    [self addSubview:self.filterSegments];

    // Search + block manipulation row (custom rounded container avoids native NSSearchField bezel artifacts)
    self.searchContainer = [[NSView alloc] initWithFrame:NSZeroRect];
    self.searchContainer.wantsLayer = YES;
    self.searchContainer.layer.cornerRadius = CSRadiusSmall;
    self.searchContainer.layer.borderWidth = 1.0;

    self.searchIcon = [[NSImageView alloc] initWithFrame:NSZeroRect];
    self.searchIcon.image = [CSTheme symbol:@"magnifyingglass" size:11.0 weight:NSFontWeightMedium];
    self.searchIcon.imageScaling = NSImageScaleProportionallyDown;
    [self.searchContainer addSubview:self.searchIcon];

    self.searchField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.searchField.bordered = NO;
    self.searchField.drawsBackground = NO;
    self.searchField.focusRingType = NSFocusRingTypeNone;
    self.searchField.placeholderString = @"Filter blocks…";
    self.searchField.font = [NSFont systemFontOfSize:11.0];
    self.searchField.cell.usesSingleLineMode = YES;
    self.searchField.cell.scrollable = YES;
    self.searchField.delegate = self;
    [self.searchField setAccessibilityLabel:@"Filter recognized text blocks"];
    [self.searchContainer addSubview:self.searchField];

    self.searchClearButton = [[NSButton alloc] initWithFrame:NSZeroRect];
    self.searchClearButton.bordered = NO;
    self.searchClearButton.image = [CSTheme symbol:@"xmark.circle.fill" size:11.0 weight:NSFontWeightMedium];
    self.searchClearButton.imagePosition = NSImageOnly;
    self.searchClearButton.hidden = YES;
    self.searchClearButton.target = self;
    self.searchClearButton.action = @selector(clearSearchClicked:);
    self.searchClearButton.toolTip = @"Clear search filter";
    [self.searchClearButton setAccessibilityLabel:@"Clear search filter"];
    [self.searchContainer addSubview:self.searchClearButton];

    [self addSubview:self.searchContainer];

    self.selectAllButton = [self smallActionButtonWithTitle:@"All" tooltip:@"Select all text blocks" action:@selector(selectAllBlocksClicked:)];
    [self addSubview:self.selectAllButton];

    self.invertButton = [self smallActionButtonWithTitle:@"Inv" tooltip:@"Invert block selection" action:@selector(invertBlocksClicked:)];
    [self addSubview:self.invertButton];

    self.clearButton = [self smallActionButtonWithTitle:@"Clr" tooltip:@"Clear selection" action:@selector(clearBlocksClicked:)];
    [self addSubview:self.clearButton];

    self.casePopUp = [[CSPopUp alloc] initWithFrame:NSZeroRect];
    self.casePopUp.items = @[@"Aa", @"abc", @"ABC", @"Title"];
    self.casePopUp.selectedIndex = 0;
    self.casePopUp.font = [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium];
    self.casePopUp.toolTip = @"Change text case before copying";
    self.casePopUp.onSelect = ^(NSInteger index) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        self.caseTransform = (CSOCRCaseTransform)index;
        [self rebuildPreviewText];
    };
    [self addSubview:self.casePopUp];

    // QR / Barcode bar (shown when detected)
    self.barcodeBar = [[NSView alloc] initWithFrame:NSZeroRect];
    self.barcodeBar.wantsLayer = YES;
    self.barcodeBar.layer.backgroundColor = [CSTheme selectedToolBackground].CGColor;
    self.barcodeBar.layer.cornerRadius = CSRadiusSmall;
    self.barcodeBar.layer.borderWidth = 1.0;
    self.barcodeBar.layer.borderColor = [CSTheme border].CGColor;
    self.barcodeBar.hidden = YES;

    self.barcodeLabel = [NSTextField labelWithString:@"QR:"];
    self.barcodeLabel.font = [NSFont monospacedSystemFontOfSize:10.0 weight:NSFontWeightMedium];
    self.barcodeLabel.textColor = [CSTheme text];
    self.barcodeLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.barcodeBar addSubview:self.barcodeLabel];

    self.barcodeCopyButton = [self smallActionButtonWithTitle:@"Copy QR" tooltip:@"Copy QR/barcode payload" action:@selector(copyBarcodeClicked:)];
    [self.barcodeBar addSubview:self.barcodeCopyButton];

    self.openBarcodeButton = [self smallActionButtonWithTitle:@"Open" tooltip:@"Open QR URL in browser" action:@selector(openBarcodeClicked:)];
    [self.barcodeBar addSubview:self.openBarcodeButton];
    [self addSubview:self.barcodeBar];

    // Editable preview text view
    self.scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.scrollView.hasVerticalScroller = YES;
    self.scrollView.hasHorizontalScroller = NO;
    self.scrollView.autohidesScrollers = YES;
    self.scrollView.borderType = NSNoBorder;
    self.scrollView.wantsLayer = YES;
    self.scrollView.layer.cornerRadius = CSRadiusMedium;
    self.scrollView.layer.borderWidth = 1.0;
    self.scrollView.layer.borderColor = [CSTheme border].CGColor;
    self.scrollView.drawsBackground = YES;
    self.scrollView.backgroundColor = [CSTheme surface];

    self.textView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 280, 120)];
    self.textView.minSize = NSMakeSize(0.0, 60.0);
    self.textView.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    self.textView.verticallyResizable = YES;
    self.textView.horizontallyResizable = NO;
    self.textView.autoresizingMask = NSViewWidthSizable;
    self.textView.textContainer.containerSize = NSMakeSize(280.0, CGFLOAT_MAX);
    self.textView.textContainer.widthTracksTextView = YES;
    self.textView.textContainerInset = NSMakeSize(8.0, 7.0);
    self.textView.drawsBackground = YES;
    self.textView.backgroundColor = [CSTheme surface];
    self.textView.richText = NO;
    self.textView.editable = YES;
    self.textView.selectable = YES;
    self.textView.allowsUndo = YES;
    self.textView.font = [NSFont monospacedSystemFontOfSize:11.5 weight:NSFontWeightRegular];
    self.textView.textColor = [CSTheme text];
    self.textView.insertionPointColor = [CSTheme accent];
    self.textView.delegate = self;

    self.scrollView.documentView = self.textView;
    [self addSubview:self.scrollView];

    // Workflow toggles
    self.autoCopyLabel = [NSTextField labelWithString:@"Auto-copy"];
    self.autoCopyLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    self.autoCopyLabel.textColor = [CSTheme mutedText];
    [self addSubview:self.autoCopyLabel];

    self.autoCopyToggle = [CSToggle toggleWithTarget:self action:@selector(workflowToggleChanged:)];
    self.autoCopyToggle.on = [CSPrefs boolForKey:CSOCRAutoCopyKey];
    [self.autoCopyToggle setAccessibilityLabel:@"Auto-copy on Text capture"];
    self.autoCopyToggle.toolTip = @"Automatically copy text when capturing in Text mode while keeping this preview open";
    [self addSubview:self.autoCopyToggle];

    self.closeAfterLabel = [NSTextField labelWithString:@"Close on copy"];
    self.closeAfterLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    self.closeAfterLabel.textColor = [CSTheme mutedText];
    [self addSubview:self.closeAfterLabel];

    self.closeAfterToggle = [CSToggle toggleWithTarget:self action:@selector(workflowToggleChanged:)];
    self.closeAfterToggle.on = [CSPrefs boolForKey:CSOCRCloseAfterCopyKey];
    [self.closeAfterToggle setAccessibilityLabel:@"Close after copy"];
    self.closeAfterToggle.toolTip = @"Close the editor right after copying text";
    [self addSubview:self.closeAfterToggle];

    // Footer action buttons
    self.selectionCopyButton = [CSButton buttonWithTitle:@"Copy text" symbol:@"doc.on.doc" kind:CSButtonKindPrimary
                                                  target:self action:@selector(copySelectionClicked:)];
    self.selectionCopyButton.symbolSize = 11.0;
    self.selectionCopyButton.toolTip = @"Copy the highlighted text or selected blocks (↩)";
    [self addSubview:self.selectionCopyButton];

    self.appendButton = [CSButton buttonWithTitle:@"+ Append" symbol:nil kind:CSButtonKindPlain
                                           target:self action:@selector(appendSelectionClicked:)];
    self.appendButton.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];
    self.appendButton.toolTip = @"Append the active text onto the end of your clipboard";
    [self addSubview:self.appendButton];

    self.allCopyButton = [CSButton buttonWithTitle:@"Copy all" symbol:nil kind:CSButtonKindPlain
                                            target:self action:@selector(copyAllClicked:)];
    self.allCopyButton.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];
    self.allCopyButton.toolTip = @"Copy all recognized text using the current format";
    [self addSubview:self.allCopyButton];

    self.moreButton = [CSButton buttonWithTitle:@"More ▾" symbol:nil kind:CSButtonKindGhost
                                         target:self action:@selector(moreToggleClicked:)];
    self.moreButton.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    self.moreButton.toolTip = @"Show formatting, filters, search, and case options";
    [self addSubview:self.moreButton];

    [self applyThemeColors];
    [self layoutControls];
}

- (NSSize)preferredSize {
    return self.expanded ? NSMakeSize(352.0, 366.0) : NSMakeSize(320.0, 236.0);
}

- (void)setExpanded:(BOOL)expanded {
    if (_expanded == expanded) {
        return;
    }
    _expanded = expanded;
    self.moreButton.title = expanded ? @"Less ▴" : @"More ▾";
    self.moreButton.toolTip = expanded
        ? @"Hide formatting and filter controls"
        : @"Show formatting, filters, search, and case options";
    [self layoutControls];
    if ([self.delegate respondsToSelector:@selector(textRecognizerView:didChangePreferredSize:)]) {
        [self.delegate textRecognizerView:self didChangePreferredSize:[self preferredSize]];
    }
}

- (void)moreToggleClicked:(id)sender {
    (void)sender;
    self.expanded = !self.expanded;
}

- (void)applyThemeColors {
    [CSTheme drawForView:self block:^{
        self.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
        self.layer.borderColor = [CSTheme border].CGColor;
        self.titleLabel.textColor = [CSTheme text];
        self.statusLabel.textColor = [CSTheme mutedText];
        self.headerDivider.layer.backgroundColor = [CSTheme subtleBorder].CGColor;
        self.closeButton.contentTintColor = [CSTheme mutedText];

        self.searchContainer.layer.backgroundColor = [CSTheme controlSurface].CGColor;
        self.searchContainer.layer.borderColor = [CSTheme border].CGColor;
        self.searchIcon.contentTintColor = [CSTheme mutedText];
        self.searchField.textColor = [CSTheme text];
        self.searchClearButton.contentTintColor = [CSTheme mutedText];

        self.barcodeBar.layer.backgroundColor = [CSTheme selectedToolBackground].CGColor;
        self.barcodeBar.layer.borderColor = [CSTheme border].CGColor;
        self.barcodeLabel.textColor = [CSTheme text];

        self.scrollView.layer.borderColor = [CSTheme border].CGColor;
        self.scrollView.backgroundColor = [CSTheme surface];
        self.textView.backgroundColor = [CSTheme surface];
        self.textView.textColor = [CSTheme text];
        self.textView.insertionPointColor = [CSTheme accent];

        self.autoCopyLabel.textColor = [CSTheme mutedText];
        self.closeAfterLabel.textColor = [CSTheme mutedText];
    }];
    [self setNeedsDisplay:YES];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self applyThemeColors];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self applyThemeColors];
}

- (CSButton *)smallActionButtonWithTitle:(NSString *)title tooltip:(NSString *)tooltip action:(SEL)action {
    CSButton *button = [CSButton buttonWithTitle:title symbol:nil kind:CSButtonKindPlain target:self action:action];
    button.font = [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium];
    button.toolTip = tooltip;
    return button;
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutControls];
}

- (void)layoutControls {
    CGFloat w = MAX(300.0, NSWidth(self.bounds));
    CGFloat h = MAX(200.0, NSHeight(self.bounds));
    CGFloat pad = 12.0;
    BOOL adv = self.expanded;

    // Header (32pt)
    self.titleLabel.frame = NSMakeRect(pad, h - 24.0, 74.0, 16.0);
    self.closeButton.frame = NSMakeRect(w - 26.0, h - 25.0, 18.0, 18.0);
    self.statusLabel.frame = NSMakeRect(90.0, h - 23.0, w - 122.0, 15.0);
    self.headerDivider.frame = NSMakeRect(0.0, h - 32.0, w, 1.0);

    // Toggle advanced controls visibility
    self.formatSegments.hidden = !adv;
    self.filterSegments.hidden = !adv;
    self.searchContainer.hidden = !adv;
    self.selectAllButton.hidden = !adv;
    self.invertButton.hidden = !adv;
    self.clearButton.hidden = !adv;
    self.casePopUp.hidden = !adv;
    self.autoCopyToggle.hidden = !adv;
    self.autoCopyLabel.hidden = !adv;
    self.closeAfterToggle.hidden = !adv;
    self.closeAfterLabel.hidden = !adv;
    self.appendButton.hidden = !adv;

    CGFloat y = h - 32.0;
    if (adv) {
        // Format bar & extract filter bar
        y = h - 32.0 - 8.0 - 24.0;
        self.formatSegments.frame = NSMakeRect(pad, y, w - pad * 2.0, 24.0);
        y -= 29.0;
        self.filterSegments.frame = NSMakeRect(pad, y, w - pad * 2.0, 24.0);

        // Search + All / Inv / Clr / Case row
        y -= 29.0;
        CGFloat caseW = 54.0;
        CGFloat miniW = 34.0;
        CGFloat rightClusterW = miniW * 3.0 + 4.0 * 2.0 + 6.0 + caseW;
        CGFloat searchW = MAX(80.0, w - pad * 2.0 - rightClusterW - 6.0);
        self.searchContainer.frame = NSMakeRect(pad, y, searchW, 22.0);
        CGFloat scW = NSWidth(self.searchContainer.bounds);
        self.searchIcon.frame = NSMakeRect(6.0, 4.0, 13.0, 14.0);
        self.searchField.frame = NSMakeRect(21.0, 3.0, MAX(30.0, scW - 38.0), 16.0);
        self.searchClearButton.frame = NSMakeRect(scW - 18.0, 3.0, 15.0, 16.0);
        CGFloat rx = pad + searchW + 6.0;
        self.selectAllButton.frame = NSMakeRect(rx, y, miniW, 22.0); rx += miniW + 4.0;
        self.invertButton.frame = NSMakeRect(rx, y, miniW, 22.0); rx += miniW + 4.0;
        self.clearButton.frame = NSMakeRect(rx, y, miniW, 22.0); rx += miniW + 6.0;
        self.casePopUp.frame = NSMakeRect(rx, y, caseW, 22.0);
    }

    // Optional QR / barcode bar
    CGFloat scrollTop = y - 8.0;
    if (!self.barcodeBar.hidden) {
        self.barcodeBar.frame = NSMakeRect(pad, y - 34.0, w - pad * 2.0, 28.0);
        CGFloat barW = NSWidth(self.barcodeBar.bounds);
        if (!self.openBarcodeButton.hidden) {
            self.openBarcodeButton.frame = NSMakeRect(barW - 51.0, 4.0, 46.0, 20.0);
            self.barcodeCopyButton.frame = NSMakeRect(barW - 116.0, 4.0, 60.0, 20.0);
            self.barcodeLabel.frame = NSMakeRect(8.0, 6.0, barW - 126.0, 16.0);
        } else {
            self.barcodeCopyButton.frame = NSMakeRect(barW - 65.0, 4.0, 60.0, 20.0);
            self.barcodeLabel.frame = NSMakeRect(8.0, 6.0, barW - 76.0, 16.0);
        }
        scrollTop = y - 40.0;
    }

    CGFloat footerY = 10.0;
    CGFloat scrollBottom = adv ? 70.0 : 48.0;
    CGFloat scrollH = MAX(56.0, scrollTop - scrollBottom);
    self.scrollView.frame = NSMakeRect(pad, scrollBottom, w - pad * 2.0, scrollH);
    CGFloat innerW = MAX(100.0, w - pad * 2.0 - 4.0);
    self.textView.frame = NSMakeRect(0, 0, innerW, MAX(scrollH, NSHeight(self.textView.frame)));
    self.textView.textContainer.containerSize = NSMakeSize(innerW, CGFLOAT_MAX);

    if (adv) {
        CGFloat toggleY = 44.0;
        self.autoCopyToggle.frame = NSMakeRect(pad, toggleY + 2.0, 34.0, 19.0);
        self.autoCopyLabel.frame = NSMakeRect(pad + 40.0, toggleY + 4.0, 74.0, 15.0);
        self.closeAfterToggle.frame = NSMakeRect(w - pad - 34.0, toggleY + 2.0, 34.0, 19.0);
        self.closeAfterLabel.frame = NSMakeRect(w - pad - 34.0 - 84.0, toggleY + 4.0, 78.0, 15.0);
        self.closeAfterLabel.alignment = NSTextAlignmentRight;

        CGFloat moreW = 54.0;
        CGFloat allW = 64.0;
        CGFloat appendW = 72.0;
        CGFloat copyW = MAX(96.0, w - pad * 2.0 - allW - appendW - moreW - 18.0);
        self.selectionCopyButton.frame = NSMakeRect(pad, footerY, copyW, 28.0);
        self.appendButton.frame = NSMakeRect(pad + copyW + 6.0, footerY, appendW, 28.0);
        self.allCopyButton.frame = NSMakeRect(pad + copyW + appendW + 12.0, footerY, allW, 28.0);
        self.moreButton.frame = NSMakeRect(w - pad - moreW, footerY, moreW, 28.0);
    } else {
        CGFloat moreW = 58.0;
        CGFloat allW = 72.0;
        CGFloat copyW = MAX(108.0, w - pad * 2.0 - allW - moreW - 12.0);
        self.selectionCopyButton.frame = NSMakeRect(pad, footerY, copyW, 28.0);
        self.allCopyButton.frame = NSMakeRect(pad + copyW + 6.0, footerY, allW, 28.0);
        self.moreButton.frame = NSMakeRect(w - pad - moreW, footerY, moreW, 28.0);
    }
}

#pragma mark - Header dragging

- (void)mouseDown:(NSEvent *)event {
    NSPoint local = [self convertPoint:event.locationInWindow fromView:nil];
    if (local.y >= NSHeight(self.bounds) - 34.0) {
        self.draggingHeader = YES;
        self.draggingChildWindow = (self.window.parentWindow != nil);
        if (self.draggingChildWindow) {
            self.dragStartInSuperview = [NSEvent mouseLocation];
            self.initialOrigin = self.window.frame.origin;
        } else {
            self.dragStartInSuperview = [self.superview convertPoint:event.locationInWindow fromView:nil];
            self.initialOrigin = self.frame.origin;
        }
        return;
    }
    [super mouseDown:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.draggingHeader) { [super mouseDragged:event]; return; }
    if (self.draggingChildWindow && self.window != nil) {
        NSPoint current = [NSEvent mouseLocation];
        [self.window setFrameOrigin:NSMakePoint(self.initialOrigin.x + (current.x - self.dragStartInSuperview.x),
                                                self.initialOrigin.y + (current.y - self.dragStartInSuperview.y))];
        return;
    }
    if (self.superview == nil) { [super mouseDragged:event]; return; }
    NSPoint current = [self.superview convertPoint:event.locationInWindow fromView:nil];
    NSRect superBounds = self.superview.bounds;
    CGFloat newX = MIN(MAX(self.initialOrigin.x + (current.x - self.dragStartInSuperview.x), 6.0), MAX(6.0, NSWidth(superBounds) - NSWidth(self.frame) - 6.0));
    CGFloat newY = MIN(MAX(self.initialOrigin.y + (current.y - self.dragStartInSuperview.y), 6.0), MAX(6.0, NSHeight(superBounds) - NSHeight(self.frame) - 6.0));
    [self setFrameOrigin:NSMakePoint(newX, newY)];
}

- (void)mouseUp:(NSEvent *)event {
    if (self.draggingHeader) { self.draggingHeader = NO; self.draggingChildWindow = NO; return; }
    [super mouseUp:event];
}

#pragma mark - State & Extraction

- (void)updateWithResult:(CSTextRecognitionResult *)result
         selectedIndexes:(NSIndexSet *)selectedIndexes {
    self.result = result;
    self.extractFilter = CSOCRExtractFilterAll;
    self.filterSegments.selectedIndex = 0;
    self.searchField.stringValue = @"";
    self.searchClearButton.hidden = YES;
    self.formatMode = (CSOCRFormatMode)[CSPrefs integerForKey:CSOCRFormatModeKey];
    self.formatSegments.selectedIndex = MAX(0, MIN(3, (NSInteger)self.formatMode));
    self.autoCopyToggle.on = [CSPrefs boolForKey:CSOCRAutoCopyKey];
    self.closeAfterToggle.on = [CSPrefs boolForKey:CSOCRCloseAfterCopyKey];
    [self updateFilterBadges];
    [self updateBarcodeBar];
    [self updateSelectedIndexes:selectedIndexes];
    [self syncCanvasHighlights];
}

- (void)updateFilterBadges {
    NSIndexSet *all = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.result.observations.count)];
    NSUInteger links = [self.result countForExtractFilter:CSOCRExtractFilterLinks indexes:all];
    NSUInteger emails = [self.result countForExtractFilter:CSOCRExtractFilterEmails indexes:all];
    NSUInteger nums = [self.result countForExtractFilter:CSOCRExtractFilterNumbers indexes:all];
    self.filterSegments.labels = @[
        @"All",
        links > 0 ? [NSString stringWithFormat:@"Links (%lu)", (unsigned long)links] : @"Links",
        emails > 0 ? [NSString stringWithFormat:@"Emails (%lu)", (unsigned long)emails] : @"Emails",
        nums > 0 ? [NSString stringWithFormat:@"Nums (%lu)", (unsigned long)nums] : @"Nums"
    ];
}

- (void)updateBarcodeBar {
    CSBarcodeObservation *firstBarcode = self.result.barcodes.firstObject;
    if (firstBarcode != nil) {
        self.barcodeBar.hidden = NO;
        NSString *prefix = self.result.barcodes.count > 1
            ? [NSString stringWithFormat:@"%@ (%lu): ", firstBarcode.symbology, (unsigned long)self.result.barcodes.count]
            : [NSString stringWithFormat:@"%@: ", firstBarcode.symbology];
        self.barcodeLabel.stringValue = [prefix stringByAppendingString:firstBarcode.payload];
        self.barcodeLabel.toolTip = firstBarcode.payload;
        self.openBarcodeButton.hidden = !firstBarcode.isURL;
    } else {
        self.barcodeBar.hidden = YES;
    }
    [self layoutControls];
}

- (void)updateSelectedIndexes:(NSIndexSet *)selectedIndexes {
    self.selectedIndexes = selectedIndexes ?: [NSIndexSet indexSet];
    [self rebuildPreviewText];
}

- (void)rebuildPreviewText {
    NSIndexSet *activeSet = self.selectedIndexes;
    NSString *query = [self.searchField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (query.length > 0 && self.result != nil) {
        NSIndexSet *matching = [self.result observationIndexesMatchingQuery:query filter:self.extractFilter];
        NSMutableIndexSet *inter = [activeSet mutableCopy];
        [inter enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
            if (![matching containsIndex:idx]) [inter removeIndex:idx];
        }];
        activeSet = inter;
    }
    NSString *composed = [self.result formattedTextForObservationIndexes:activeSet
                                                                  format:self.formatMode
                                                                  filter:self.extractFilter
                                                           caseTransform:self.caseTransform] ?: @"";
    self.textView.string = composed;
    [self.textView setSelectedRange:NSMakeRange(0, 0)];
    [self refreshControls];
}

- (void)syncCanvasHighlights {
    if (![self.delegate respondsToSelector:@selector(textRecognizerView:didHighlightMatchingIndexes:)]) {
        return;
    }
    NSString *query = [self.searchField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (query.length == 0 && self.extractFilter == CSOCRExtractFilterAll) {
        [self.delegate textRecognizerView:self didHighlightMatchingIndexes:nil];
        return;
    }
    NSIndexSet *matching = [self.result observationIndexesMatchingQuery:query filter:self.extractFilter];
    [self.delegate textRecognizerView:self didHighlightMatchingIndexes:matching];
}

- (void)refreshControls {
    NSUInteger totalBlocks = self.result.observations.count;
    NSUInteger selectedBlocks = self.selectedIndexes.count;
    NSRange highlighted = self.textView.selectedRange;
    NSString *editorText = self.textView.string ?: @"";
    NSString *trimmedEditor = [editorText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    NSUInteger words = 0;
    if (trimmedEditor.length > 0) {
        NSArray<NSString *> *parts = [trimmedEditor componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        for (NSString *p in parts) { if (p.length > 0) words++; }
    }

    if (highlighted.length > 0 && NSMaxRange(highlighted) <= editorText.length) {
        NSString *sub = [[editorText substringWithRange:highlighted]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        self.statusLabel.stringValue = [NSString stringWithFormat:@"%lu chars highlighted", (unsigned long)sub.length];
        self.selectionCopyButton.title = [NSString stringWithFormat:@"Copy (%lu)", (unsigned long)sub.length];
        self.selectionCopyButton.enabled = sub.length > 0;
        self.appendButton.enabled = sub.length > 0;
    } else {
        self.statusLabel.stringValue = totalBlocks > 0
            ? [NSString stringWithFormat:@"%lu/%lu · %luw · %luc",
               (unsigned long)selectedBlocks, (unsigned long)totalBlocks,
               (unsigned long)words, (unsigned long)trimmedEditor.length]
            : [NSString stringWithFormat:@"%lu chars", (unsigned long)trimmedEditor.length];
        self.selectionCopyButton.title = (selectedBlocks > 0 && selectedBlocks < totalBlocks)
            ? [NSString stringWithFormat:@"Copy (%lu)", (unsigned long)selectedBlocks]
            : @"Copy text";
        self.selectionCopyButton.enabled = trimmedEditor.length > 0;
        self.appendButton.enabled = trimmedEditor.length > 0;
    }

    NSString *fullTrimmed = [self.result.fullText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.allCopyButton.enabled = fullTrimmed.length > 0;
    self.selectAllButton.enabled = (totalBlocks > 0 && selectedBlocks < totalBlocks);
    self.invertButton.enabled = (totalBlocks > 0);
    self.clearButton.enabled = (selectedBlocks > 0);
}

#pragma mark - Delegates

- (void)textViewDidChangeSelection:(NSNotification *)notification {
    if (notification.object == self.textView) [self refreshControls];
}

- (void)textDidChange:(NSNotification *)notification {
    if (notification.object == self.textView) [self refreshControls];
}

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object == self.searchField) {
        self.searchClearButton.hidden = (self.searchField.stringValue.length == 0);
        [self syncCanvasHighlights];
        [self rebuildPreviewText];
    }
}

- (void)clearSearchClicked:(id)sender {
    (void)sender;
    self.searchField.stringValue = @"";
    self.searchClearButton.hidden = YES;
    [self syncCanvasHighlights];
    [self rebuildPreviewText];
}

#pragma mark - Actions

- (void)workflowToggleChanged:(CSToggle *)sender {
    sender.needsDisplay = YES;
    if (sender == self.autoCopyToggle) {
        [CSPrefs setBool:sender.on forKey:CSOCRAutoCopyKey];
    } else if (sender == self.closeAfterToggle) {
        [CSPrefs setBool:sender.on forKey:CSOCRCloseAfterCopyKey];
    }
}

- (BOOL)hasDetectedBarcodes {
    return self.result.barcodes.count > 0;
}

- (void)triggerCopyBarcode {
    [self copyBarcodeClicked:self.barcodeCopyButton];
}

- (void)copyBarcodeClicked:(NSButton *)sender {
    CSBarcodeObservation *first = self.result.barcodes.firstObject;
    if (first.payload.length == 0) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:first.payload forType:NSPasteboardTypeString];
    sender.title = @"Copied!";
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        weakSelf.barcodeCopyButton.title = @"Copy QR";
    });
    [self.delegate textRecognizerView:self didCopyText:first.payload];
}

- (void)openBarcodeClicked:(NSButton *)sender {
    CSBarcodeObservation *first = self.result.barcodes.firstObject;
    if (!first.isURL) return;
    NSString *trimmed = [first.payload stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSURL *url = [NSURL URLWithString:trimmed];
    if (url == nil) return;
    [[NSWorkspace sharedWorkspace] openURL:url];
    if ([self.delegate respondsToSelector:@selector(textRecognizerView:didOpenBarcodeURL:)]) {
        [self.delegate textRecognizerView:self didOpenBarcodeURL:url];
    }
}

- (NSString *)effectiveTextToCopy {
    NSString *editorText = self.textView.string ?: @"";
    NSRange highlighted = self.textView.selectedRange;
    if (highlighted.length > 0 && NSMaxRange(highlighted) <= editorText.length) {
        NSString *trimmedSub = [[editorText substringWithRange:highlighted]
                                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmedSub.length > 0) return trimmedSub;
    }
    return [editorText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)setHighlightedRange:(NSRange)range {
    NSString *editorText = self.textView.string ?: @"";
    [self.textView setSelectedRange:NSIntersectionRange(range, NSMakeRange(0, editorText.length))];
    [self refreshControls];
}

- (void)triggerCopySelection { [self copySelectionClicked:self.selectionCopyButton]; }
- (void)triggerAppendSelection { [self appendSelectionClicked:self.appendButton]; }
- (void)triggerCopyAll { [self copyAllClicked:self.allCopyButton]; }

- (void)copySelectionClicked:(NSButton *)sender {
    NSString *toCopy = [self effectiveTextToCopy];
    if (toCopy.length == 0) return;
    [self writeToPasteboard:toCopy flashButton:sender label:@"Copied!" indexes:self.selectedIndexes appended:NO];
}

- (void)appendSelectionClicked:(NSButton *)sender {
    NSString *toAppend = [self effectiveTextToCopy];
    if (toAppend.length == 0) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSString *existing = [pb stringForType:NSPasteboardTypeString] ?: @"";
    NSString *combined = existing.length > 0 ? [NSString stringWithFormat:@"%@\n%@", existing, toAppend] : toAppend;
    [self writeToPasteboard:combined flashButton:sender label:@"Added!" indexes:self.selectedIndexes appended:YES];
}

- (void)copyAllClicked:(NSButton *)sender {
    NSIndexSet *all = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.result.observations.count)];
    NSString *full = [self.result formattedTextForObservationIndexes:all
                                                              format:self.formatMode
                                                              filter:self.extractFilter
                                                       caseTransform:self.caseTransform];
    if (full.length == 0) {
        full = [self.result.fullText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (full.length == 0) return;
    [self writeToPasteboard:full flashButton:sender label:@"Copied!" indexes:all appended:NO];
}

- (void)writeToPasteboard:(NSString *)string flashButton:(NSButton *)button label:(NSString *)label indexes:(NSIndexSet *)indexes appended:(BOOL)appended {
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:string forType:NSPasteboardTypeString];

    button.title = label;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        if (button == self.allCopyButton) button.title = @"Copy all";
        else if (button == self.appendButton) button.title = @"+ Append";
        else [self refreshControls];
    });

    if ([self.delegate respondsToSelector:@selector(textRecognizerView:didCopyBlockIndexes:appended:)]) {
        [self.delegate textRecognizerView:self didCopyBlockIndexes:indexes appended:appended];
    }
    [self.delegate textRecognizerView:self didCopyText:string];
}

- (void)selectAllBlocksClicked:(id)sender { [self.delegate textRecognizerViewDidRequestSelectAllBlocks:self]; }
- (void)clearBlocksClicked:(id)sender { [self.delegate textRecognizerViewDidRequestClearBlocks:self]; }
- (void)invertBlocksClicked:(id)sender {
    if ([self.delegate respondsToSelector:@selector(textRecognizerViewDidRequestInvertBlocks:)]) {
        [self.delegate textRecognizerViewDidRequestInvertBlocks:self];
    }
}
- (void)closeClicked:(id)sender { [self.delegate textRecognizerViewDidRequestClose:self]; }

@end
