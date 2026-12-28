#import "TextOptionsView.h"
#import "CSTheme.h"
#import "CSControls.h"

@interface TextOptionsView ()

@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSButton *closeButton;
@property (nonatomic, strong) NSView *headerDivider;
@property (nonatomic, strong) NSTextField *hintLabel;

// Text controls
@property (nonatomic, strong) NSView *textGroup;
@property (nonatomic, strong) NSSlider *sizeSlider;
@property (nonatomic, strong) NSTextField *sizeValueLabel;
@property (nonatomic, strong) NSTextField *boldLabel;
@property (nonatomic, strong) CSToggle *boldToggle;
@property (nonatomic, strong) NSTextField *backgroundLabel;
@property (nonatomic, strong) CSToggle *backgroundToggle;

// Spotlight controls
@property (nonatomic, strong) NSView *spotlightGroup;
@property (nonatomic, strong) CSSegments *spotlightShapeSegment;
@property (nonatomic, strong) NSSlider *spotlightDimSlider;
@property (nonatomic, strong) NSTextField *spotlightDimValueLabel;
@property (nonatomic, strong) NSTextField *spotlightFeatherLabel;
@property (nonatomic, strong) CSToggle *spotlightFeatherToggle;

// Contextual segmented control (Redact / Arrow / Rect / Callout / Loupe)
@property (nonatomic, strong) NSView *contextGroup;
@property (nonatomic, strong) CSSegments *contextSegment;
@property (nonatomic, strong) NSSlider *loupeSlider;
@property (nonatomic, strong) NSTextField *loupeValueLabel;
@property (nonatomic) ToolType activeContextTool;

@property (nonatomic) BOOL updating;
@property (nonatomic) BOOL draggingHeader;
@property (nonatomic) NSPoint dragStartScreen;
@property (nonatomic) NSPoint initialOrigin;
@property (nonatomic) BOOL draggingChildWindow;

@end

@implementation TextOptionsView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        _activeContextTool = ToolTypeText;
        [self build];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow {
    return NO;
}

- (NSSize)preferredSize {
    if (!self.spotlightGroup.hidden) {
        return NSMakeSize(236.0, 162.0);
    }
    if (!self.textGroup.hidden) {
        return NSMakeSize(236.0, 164.0);
    }
    return NSMakeSize(236.0, 98.0);
}

- (void)build {
    self.wantsLayer = YES;
    self.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
    self.layer.cornerRadius = CSRadiusLarge;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [CSTheme border].CGColor;
    self.layer.masksToBounds = YES;

    self.titleLabel = [NSTextField labelWithString:@"Text options"];
    self.titleLabel.font = [NSFont systemFontOfSize:12.0 weight:NSFontWeightSemibold];
    self.titleLabel.textColor = [CSTheme text];
    [self addSubview:self.titleLabel];

    self.headerDivider = [[NSView alloc] initWithFrame:NSZeroRect];
    self.headerDivider.wantsLayer = YES;
    self.headerDivider.layer.backgroundColor = [CSTheme subtleBorder].CGColor;
    [self addSubview:self.headerDivider];

    self.closeButton = [[NSButton alloc] initWithFrame:NSZeroRect];
    self.closeButton.bordered = NO;
    self.closeButton.bezelStyle = NSBezelStyleInline;
    NSImage *closeImg = [NSImage imageWithSystemSymbolName:@"xmark" accessibilityDescription:@"Close Options"];
    if (closeImg != nil) {
        self.closeButton.image = closeImg;
        self.closeButton.imagePosition = NSImageOnly;
    } else {
        self.closeButton.title = @"×";
    }
    self.closeButton.contentTintColor = [CSTheme mutedText];
    self.closeButton.toolTip = @"Hide tool options";
    self.closeButton.target = self;
    self.closeButton.action = @selector(closeClicked:);
    [self addSubview:self.closeButton];

    [self buildTextGroup];
    [self buildSpotlightGroup];
    [self buildContextGroup];

    self.hintLabel = [NSTextField labelWithString:@"Click canvas to type. Return commits;\nShift+Return adds line. Double-click edits."];
    self.hintLabel.font = [NSFont systemFontOfSize:9.5 weight:NSFontWeightRegular];
    self.hintLabel.textColor = [CSTheme mutedText];
    self.hintLabel.maximumNumberOfLines = 2;
    self.hintLabel.lineBreakMode = NSLineBreakByWordWrapping;
    [self addSubview:self.hintLabel];

    [self layoutControls];
}

- (void)closeClicked:(id)sender {
    if (self.onRequestClose != nil) {
        self.onRequestClose();
    } else {
        self.hidden = YES;
    }
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutControls];
}

- (void)layoutControls {
    CGFloat w = MAX(NSWidth(self.bounds), 220.0);
    CGFloat h = MAX(NSHeight(self.bounds), 90.0);

    self.titleLabel.frame = NSMakeRect(12.0, h - 24.0, w - 42.0, 16.0);
    self.closeButton.frame = NSMakeRect(w - 26.0, h - 25.0, 18.0, 18.0);
    self.headerDivider.frame = NSMakeRect(0.0, h - 32.0, w, 1.0);
    self.hintLabel.frame = NSMakeRect(12.0, 8.0, w - 24.0, 26.0);

    CGFloat groupY = 36.0;
    CGFloat groupH = MAX(28.0, h - 70.0);
    self.textGroup.frame = NSMakeRect(0, groupY, w, groupH);
    self.spotlightGroup.frame = NSMakeRect(0, groupY, w, groupH);
    self.contextGroup.frame = NSMakeRect(0, groupY, w, groupH);

    // Subviews inside textGroup
    if (groupH >= 74.0) {
        self.sizeSlider.frame = NSMakeRect(50.0, groupH - 28.0, w - 106.0, 20.0);
        self.sizeValueLabel.frame = NSMakeRect(w - 54.0, groupH - 25.0, 42.0, 14.0);
        for (NSView *v in self.textGroup.subviews) {
            if ([v isKindOfClass:[NSTextField class]] && v != self.sizeValueLabel && v != self.boldLabel && v != self.backgroundLabel) {
                v.frame = NSMakeRect(12.0, groupH - 25.0, 36.0, 14.0);
            }
        }
        self.boldLabel.frame = NSMakeRect(12.0, 34.0, w - 72.0, 16.0);
        self.boldToggle.frame = NSMakeRect(w - 48.0, 31.0, 36.0, 21.0);
        self.backgroundLabel.frame = NSMakeRect(12.0, 7.0, w - 72.0, 16.0);
        self.backgroundToggle.frame = NSMakeRect(w - 48.0, 4.0, 36.0, 21.0);
    }

    // Subviews inside spotlightGroup
    if (groupH >= 80.0) {
        self.spotlightShapeSegment.frame = NSMakeRect(12.0, groupH - 28.0, w - 24.0, 26.0);
        self.spotlightDimSlider.frame = NSMakeRect(48.0, groupH - 54.0, w - 104.0, 20.0);
        self.spotlightDimValueLabel.frame = NSMakeRect(w - 54.0, groupH - 51.0, 42.0, 14.0);
        for (NSView *v in self.spotlightGroup.subviews) {
            if ([v isKindOfClass:[NSTextField class]] && v != self.spotlightDimValueLabel && v != self.spotlightFeatherLabel) {
                v.frame = NSMakeRect(12.0, groupH - 51.0, 34.0, 14.0);
            }
        }
        self.spotlightFeatherLabel.frame = NSMakeRect(12.0, 8.0, w - 72.0, 16.0);
        self.spotlightFeatherToggle.frame = NSMakeRect(w - 48.0, 5.0, 36.0, 21.0);
    }

    // Subviews inside contextGroup (compact 1-row)
    CGFloat midY = floor((groupH - 24.0) * 0.5);
    self.contextSegment.frame = NSMakeRect(12.0, midY - 1.0, w - 24.0, 26.0);
    self.loupeSlider.frame = NSMakeRect(12.0, midY + 2.0, w - 70.0, 20.0);
    self.loupeValueLabel.frame = NSMakeRect(w - 56.0, midY + 5.0, 44.0, 15.0);
}

- (void)buildTextGroup {
    self.textGroup = [[NSView alloc] initWithFrame:NSMakeRect(0, 36, 232, 74)];
    [self addSubview:self.textGroup];

    NSTextField *sizeLabel = [NSTextField labelWithString:@"Size"];
    sizeLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    sizeLabel.textColor = [CSTheme mutedText];
    [self.textGroup addSubview:sizeLabel];

    self.sizeSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.sizeSlider.trackFillColor = [CSTheme accent];
    self.sizeSlider.minValue = 10;
    self.sizeSlider.maxValue = 72;
    self.sizeSlider.doubleValue = 18;
    self.sizeSlider.target = self;
    self.sizeSlider.action = @selector(sizeChanged:);
    [self.textGroup addSubview:self.sizeSlider];

    self.sizeValueLabel = [NSTextField labelWithString:@"18 pt"];
    self.sizeValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightSemibold];
    self.sizeValueLabel.textColor = [CSTheme text];
    self.sizeValueLabel.alignment = NSTextAlignmentRight;
    [self.textGroup addSubview:self.sizeValueLabel];

    self.boldLabel = [NSTextField labelWithString:@"Bold"];
    self.boldLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    self.boldLabel.textColor = [CSTheme text];
    [self.textGroup addSubview:self.boldLabel];

    self.boldToggle = [CSToggle toggleWithTarget:self action:@selector(styleChanged:)];
    self.boldToggle.on = YES;
    [self.boldToggle setAccessibilityLabel:@"Bold"];
    [self.textGroup addSubview:self.boldToggle];

    self.backgroundLabel = [NSTextField labelWithString:@"Background"];
    self.backgroundLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    self.backgroundLabel.textColor = [CSTheme text];
    [self.textGroup addSubview:self.backgroundLabel];

    self.backgroundToggle = [CSToggle toggleWithTarget:self action:@selector(styleChanged:)];
    self.backgroundToggle.on = NO;
    [self.backgroundToggle setAccessibilityLabel:@"Background"];
    [self.textGroup addSubview:self.backgroundToggle];
}

- (void)buildSpotlightGroup {
    self.spotlightGroup = [[NSView alloc] initWithFrame:NSMakeRect(0, 36, 232, 90)];
    self.spotlightGroup.hidden = YES;
    [self addSubview:self.spotlightGroup];

    self.spotlightShapeSegment = [[CSSegments alloc] initWithFrame:NSZeroRect];
    self.spotlightShapeSegment.labels = @[@"Rounded", @"Circle", @"Pill"];
    __weak typeof(self) weakSelf = self;
    self.spotlightShapeSegment.onSelect = ^(NSInteger index) { [weakSelf spotlightChanged:nil]; };
    [self.spotlightGroup addSubview:self.spotlightShapeSegment];

    NSTextField *dimLabel = [NSTextField labelWithString:@"Dim"];
    dimLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    dimLabel.textColor = [CSTheme mutedText];
    [self.spotlightGroup addSubview:dimLabel];

    self.spotlightDimSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.spotlightDimSlider.trackFillColor = [CSTheme accent];
    self.spotlightDimSlider.minValue = 0.25;
    self.spotlightDimSlider.maxValue = 0.85;
    self.spotlightDimSlider.doubleValue = 0.58;
    self.spotlightDimSlider.target = self;
    self.spotlightDimSlider.action = @selector(spotlightChanged:);
    [self.spotlightGroup addSubview:self.spotlightDimSlider];

    self.spotlightDimValueLabel = [NSTextField labelWithString:@"58%"];
    self.spotlightDimValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightSemibold];
    self.spotlightDimValueLabel.textColor = [CSTheme text];
    self.spotlightDimValueLabel.alignment = NSTextAlignmentRight;
    [self.spotlightGroup addSubview:self.spotlightDimValueLabel];

    self.spotlightFeatherLabel = [NSTextField labelWithString:@"Soft edge"];
    self.spotlightFeatherLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    self.spotlightFeatherLabel.textColor = [CSTheme text];
    [self.spotlightGroup addSubview:self.spotlightFeatherLabel];

    self.spotlightFeatherToggle = [CSToggle toggleWithTarget:self action:@selector(spotlightChanged:)];
    self.spotlightFeatherToggle.on = YES;
    [self.spotlightFeatherToggle setAccessibilityLabel:@"Soft edge"];
    [self.spotlightGroup addSubview:self.spotlightFeatherToggle];
}

- (void)buildContextGroup {
    self.contextGroup = [[NSView alloc] initWithFrame:NSMakeRect(0, 36, 232, 34)];
    self.contextGroup.hidden = YES;
    [self addSubview:self.contextGroup];

    self.contextSegment = [[CSSegments alloc] initWithFrame:NSZeroRect];
    __weak typeof(self) weakSelf = self;
    self.contextSegment.onSelect = ^(NSInteger index) { [weakSelf contextSegmentChanged:weakSelf.contextSegment]; };
    [self.contextGroup addSubview:self.contextSegment];

    self.loupeSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.loupeSlider.trackFillColor = [CSTheme accent];
    self.loupeSlider.minValue = 1.5;
    self.loupeSlider.maxValue = 4.0;
    self.loupeSlider.doubleValue = 2.2;
    self.loupeSlider.target = self;
    self.loupeSlider.action = @selector(loupeSliderChanged:);
    self.loupeSlider.hidden = YES;
    [self.contextGroup addSubview:self.loupeSlider];

    self.loupeValueLabel = [NSTextField labelWithString:@"2.2×"];
    self.loupeValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightSemibold];
    self.loupeValueLabel.textColor = [CSTheme text];
    self.loupeValueLabel.alignment = NSTextAlignmentRight;
    self.loupeValueLabel.hidden = YES;
    [self.contextGroup addSubview:self.loupeValueLabel];
}

#pragma mark - Header dragging

- (void)mouseDown:(NSEvent *)event {
    NSPoint local = [self convertPoint:event.locationInWindow fromView:nil];
    if (local.y >= NSHeight(self.bounds) - 28.0) {
        self.draggingHeader = YES;
        self.draggingChildWindow = (self.window.parentWindow != nil);
        if (self.draggingChildWindow) {
            self.dragStartScreen = [NSEvent mouseLocation];
            self.initialOrigin = self.window.frame.origin;
        } else {
            self.dragStartScreen = [self.superview convertPoint:event.locationInWindow fromView:nil];
            self.initialOrigin = self.frame.origin;
        }
        return;
    }
    [super mouseDown:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.draggingHeader) {
        [super mouseDragged:event];
        return;
    }
    if (self.draggingChildWindow && self.window != nil) {
        NSPoint current = [NSEvent mouseLocation];
        CGFloat dx = current.x - self.dragStartScreen.x;
        CGFloat dy = current.y - self.dragStartScreen.y;
        [self.window setFrameOrigin:NSMakePoint(self.initialOrigin.x + dx, self.initialOrigin.y + dy)];
        return;
    }
    if (self.superview == nil) {
        [super mouseDragged:event];
        return;
    }
    NSPoint current = [self.superview convertPoint:event.locationInWindow fromView:nil];
    CGFloat dx = current.x - self.dragStartScreen.x;
    CGFloat dy = current.y - self.dragStartScreen.y;
    NSRect superBounds = self.superview.bounds;
    CGFloat newX = MIN(MAX(self.initialOrigin.x + dx, 6.0), MAX(6.0, NSWidth(superBounds) - NSWidth(self.frame) - 6.0));
    CGFloat newY = MIN(MAX(self.initialOrigin.y + dy, 6.0), MAX(6.0, NSHeight(superBounds) - NSHeight(self.frame) - 6.0));
    [self setFrameOrigin:NSMakePoint(newX, newY)];
}

- (void)mouseUp:(NSEvent *)event {
    if (self.draggingHeader) {
        self.draggingHeader = NO;
        self.draggingChildWindow = NO;
        return;
    }
    [super mouseUp:event];
}

#pragma mark - Modes

- (void)setFontSize:(CGFloat)fontSize bold:(BOOL)bold background:(BOOL)background {
    self.updating = YES;
    self.titleLabel.stringValue = @"Text options";
    self.textGroup.hidden = NO;
    self.spotlightGroup.hidden = YES;
    self.contextGroup.hidden = YES;
    self.sizeSlider.doubleValue = fontSize;
    self.sizeValueLabel.stringValue = [NSString stringWithFormat:@"%ld pt", (long)lround(fontSize)];
    self.boldToggle.on = bold;
    self.backgroundToggle.on = background;
    self.hintLabel.stringValue = @"Click canvas to type. Return commits;\nShift+Return adds line. Double-click edits.";
    [self layoutControls];
    self.updating = NO;
}

- (void)configureForSpotlightShape:(CSSpotlightShape)shape dimOpacity:(CGFloat)dimOpacity feather:(BOOL)feather {
    self.updating = YES;
    self.titleLabel.stringValue = @"Spotlight";
    self.textGroup.hidden = YES;
    self.spotlightGroup.hidden = NO;
    self.contextGroup.hidden = YES;
    self.spotlightShapeSegment.selectedIndex = (NSInteger)shape;
    self.spotlightDimSlider.doubleValue = dimOpacity;
    self.spotlightDimValueLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)lround(dimOpacity * 100.0)];
    self.spotlightFeatherToggle.on = feather;
    self.hintLabel.stringValue = @"Drag to highlight regions. Click to adjust.";
    [self layoutControls];
    self.updating = NO;
}

- (void)configureForRedactMode:(CSRedactMode)mode {
    self.updating = YES;
    self.activeContextTool = ToolTypePixelate;
    self.titleLabel.stringValue = @"Redact style";
    self.textGroup.hidden = YES;
    self.spotlightGroup.hidden = YES;
    self.contextGroup.hidden = NO;
    self.contextSegment.hidden = NO;
    self.loupeSlider.hidden = YES;
    self.loupeValueLabel.hidden = YES;
    self.contextSegment.labels = @[@"Pixelate", @"Blur"];
    self.contextSegment.selectedIndex = (NSInteger)mode;
    self.hintLabel.stringValue = @"Drag over text or faces. Width sets strength.";
    [self layoutControls];
    self.updating = NO;
}

- (void)configureForArrowCurved:(BOOL)curved {
    self.updating = YES;
    self.activeContextTool = ToolTypeArrow;
    self.titleLabel.stringValue = @"Arrow style";
    self.textGroup.hidden = YES;
    self.spotlightGroup.hidden = YES;
    self.contextGroup.hidden = NO;
    self.contextSegment.hidden = NO;
    self.loupeSlider.hidden = YES;
    self.loupeValueLabel.hidden = YES;
    self.contextSegment.labels = @[@"Straight", @"Curved arc"];
    self.contextSegment.selectedIndex = curved ? 1 : 0;
    self.hintLabel.stringValue = @"Hold Shift to snap. Select to curve handle.";
    [self layoutControls];
    self.updating = NO;
}

- (void)configureForRectangleRounded:(BOOL)rounded {
    self.updating = YES;
    self.activeContextTool = ToolTypeRectangle;
    self.titleLabel.stringValue = @"Rectangle style";
    self.textGroup.hidden = YES;
    self.spotlightGroup.hidden = YES;
    self.contextGroup.hidden = NO;
    self.contextSegment.hidden = NO;
    self.loupeSlider.hidden = YES;
    self.loupeValueLabel.hidden = YES;
    self.contextSegment.labels = @[@"Sharp", @"Rounded"];
    self.contextSegment.selectedIndex = rounded ? 1 : 0;
    self.hintLabel.stringValue = @"Hold Option or press F to fill. Shift squares.";
    [self layoutControls];
    self.updating = NO;
}

- (void)configureForCalloutSpeechBubble:(BOOL)speechBubble {
    self.updating = YES;
    self.activeContextTool = ToolTypeCallout;
    self.titleLabel.stringValue = @"Callout style";
    self.textGroup.hidden = YES;
    self.spotlightGroup.hidden = YES;
    self.contextGroup.hidden = NO;
    self.contextSegment.hidden = NO;
    self.loupeSlider.hidden = YES;
    self.loupeValueLabel.hidden = YES;
    self.contextSegment.labels = @[@"Step badge", @"Speech bubble"];
    self.contextSegment.selectedIndex = speechBubble ? 1 : 0;
    self.hintLabel.stringValue = @"Click to stamp or drag for a pointer tail.";
    [self layoutControls];
    self.updating = NO;
}

- (void)configureForLoupeMagnification:(CGFloat)magnification {
    self.updating = YES;
    self.activeContextTool = ToolTypeLoupe;
    self.titleLabel.stringValue = @"Loupe zoom";
    self.textGroup.hidden = YES;
    self.spotlightGroup.hidden = YES;
    self.contextGroup.hidden = NO;
    self.contextSegment.hidden = YES;
    self.loupeSlider.hidden = NO;
    self.loupeValueLabel.hidden = NO;
    self.loupeSlider.doubleValue = magnification;
    self.loupeValueLabel.stringValue = [NSString stringWithFormat:@"%.1f×", magnification];
    self.hintLabel.stringValue = @"Click or drag to place a zoom lens.";
    [self layoutControls];
    self.updating = NO;
}

#pragma mark - Actions

- (void)sizeChanged:(NSSlider *)sender {
    self.sizeValueLabel.stringValue = [NSString stringWithFormat:@"%ld pt", (long)lround(sender.doubleValue)];
    [self notifyChange];
}

- (void)styleChanged:(id)sender {
    if ([sender isKindOfClass:[NSView class]]) { ((NSView *)sender).needsDisplay = YES; }
    [self notifyChange];
}

- (void)notifyChange {
    if (self.updating || self.onChange == nil) {
        return;
    }
    self.onChange((CGFloat)self.sizeSlider.doubleValue,
                  self.boldToggle.on,
                  self.backgroundToggle.on);
}

- (void)spotlightChanged:(id)sender {
    if (self.updating) {
        return;
    }
    if ([sender isKindOfClass:[NSView class]]) { ((NSView *)sender).needsDisplay = YES; }
    CGFloat dim = (CGFloat)self.spotlightDimSlider.doubleValue;
    self.spotlightDimValueLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)lround(dim * 100.0)];
    if (self.onSpotlightChange != nil) {
        self.onSpotlightChange((CSSpotlightShape)self.spotlightShapeSegment.selectedIndex,
                               dim,
                               self.spotlightFeatherToggle.on);
    }
}

- (void)contextSegmentChanged:(CSSegments *)sender {
    if (self.updating) {
        return;
    }
    NSInteger idx = sender.selectedIndex;
    switch (self.activeContextTool) {
        case ToolTypePixelate:
            if (self.onRedactChange != nil) {
                self.onRedactChange((CSRedactMode)idx);
            }
            break;
        case ToolTypeArrow:
            if (self.onArrowChange != nil) {
                self.onArrowChange(idx == 1);
            }
            break;
        case ToolTypeRectangle:
            if (self.onRectChange != nil) {
                self.onRectChange(idx == 1);
            }
            break;
        case ToolTypeCallout:
            if (self.onCalloutChange != nil) {
                self.onCalloutChange(idx == 1);
            }
            break;
        default:
            break;
    }
}

- (void)loupeSliderChanged:(NSSlider *)sender {
    if (self.updating) {
        return;
    }
    CGFloat mag = (CGFloat)sender.doubleValue;
    self.loupeValueLabel.stringValue = [NSString stringWithFormat:@"%.1f×", mag];
    if (self.onLoupeChange != nil) {
        self.onLoupeChange(mag);
    }
}

@end
