#import "CSControls.h"
#import "CSTheme.h"

static NSDictionary *TextAttributes(NSFont *font, NSColor *color) {
    return @{NSFontAttributeName: font, NSForegroundColorAttributeName: color};
}

static NSTrackingArea *HoverArea(NSView *view) {
    return [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                        options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                          owner:view
                                       userInfo:nil];
}

#pragma mark - CSButton

@interface CSButton ()
- (void)drawContents;
@property (nonatomic) BOOL hovered;
@end

@implementation CSButton

+ (instancetype)buttonWithTitle:(nullable NSString *)title
                         symbol:(nullable NSString *)symbol
                           kind:(CSButtonKind)kind
                         target:(nullable id)target
                         action:(nullable SEL)action {
    CSButton *button = [[self alloc] initWithFrame:NSZeroRect];
    button.title = title ?: @"";
    button.symbolName = symbol;
    button.kind = kind;
    button.target = target;
    button.action = action;
    return button;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.bordered = NO;
        self.font = [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium];
        _symbolSize = 12.5;
        [self addTrackingArea:HoverArea(self)];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)setTitle:(NSString *)title { [super setTitle:title]; self.needsDisplay = YES; }
- (void)setSymbolName:(NSString *)name { _symbolName = [name copy]; self.needsDisplay = YES; }
- (void)setHint:(NSString *)hint { _hint = [hint copy]; self.needsDisplay = YES; }
- (void)setActive:(BOOL)active { _active = active; self.needsDisplay = YES; }
- (void)setKind:(CSButtonKind)kind { _kind = kind; self.needsDisplay = YES; }
- (void)setHovered:(BOOL)hovered { _hovered = hovered; self.needsDisplay = YES; }
- (void)setHighlighted:(BOOL)flag { [super setHighlighted:flag]; self.needsDisplay = YES; }
- (void)highlight:(BOOL)flag { [super highlight:flag]; self.needsDisplay = YES; }

- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NO; }
- (void)viewDidMoveToWindow { [super viewDidMoveToWindow]; self.hovered = NO; }

- (NSColor *)accent { return self.accentColor ?: [CSTheme accent]; }

- (CGFloat)hintPillWidth {
    if (self.hint.length == 0) {
        return 0.0;
    }
    NSFont *hintFont = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    return ceil([self.hint sizeWithAttributes:@{NSFontAttributeName: hintFont}].width) + 10.0;
}

- (CGFloat)fittingWidth {
    CGFloat width = self.kind == CSButtonKindStudio ? 24.0 : 22.0;
    if (self.symbolName != nil) {
        width += [CSTheme symbol:self.symbolName size:self.symbolSize weight:NSFontWeightSemibold].size.width;
    }
    if (self.title.length > 0) {
        width += [self.title sizeWithAttributes:@{NSFontAttributeName: self.font}].width;
        width += self.symbolName != nil ? 6.0 : 2.0;
    }
    if (self.hint.length > 0) {
        width += [self hintPillWidth] + 7.0;
    }
    return ceil(width);
}

- (NSSize)intrinsicContentSize { return NSMakeSize([self fittingWidth], 28.0); }

- (void)drawBackground {
    NSRect rect = NSInsetRect(self.bounds, 0.5, 0.5);
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:CSRadiusMedium yRadius:CSRadiusMedium];
    NSColor *fill = nil;
    NSColor *stroke = nil;
    CGFloat strokeW = 1.0;

    if (self.kind == CSButtonKindPrimary && self.isEnabled) {
        fill = [self accent];
        if (self.isHighlighted) {
            fill = [fill blendedColorWithFraction:0.18 ofColor:[NSColor blackColor]];
        } else if (self.hovered) {
            fill = [fill blendedColorWithFraction:0.10 ofColor:[NSColor whiteColor]];
        }
        stroke = [[NSColor whiteColor] colorWithAlphaComponent:[CSTheme isDark] ? 0.18 : 0.22];
    } else if (self.kind == CSButtonKindStudio && self.isEnabled) {
        BOOL dark = [CSTheme isDark];
        CGFloat alpha = self.isHighlighted ? (dark ? 0.36 : 0.26) : (self.hovered ? (dark ? 0.28 : 0.20) : (dark ? 0.20 : 0.14));
        fill = [[self accent] colorWithAlphaComponent:alpha];
        stroke = [[self accent] colorWithAlphaComponent:self.hovered ? 0.85 : 0.62];
        strokeW = 1.25;
    } else if (self.active) {
        fill = [[self accent] colorWithAlphaComponent:self.hovered ? 0.26 : 0.18];
        stroke = [[self accent] colorWithAlphaComponent:0.38];
    } else if (self.isHighlighted) {
        fill = [CSTheme border];
        stroke = [CSTheme border];
    } else if (self.hovered && self.isEnabled) {
        fill = [CSTheme hoverBackground];
        stroke = [CSTheme border];
    } else if (self.kind != CSButtonKindGhost) {
        fill = [CSTheme pillSurface];
        stroke = [CSTheme border];
    }
    if (fill != nil) {
        [fill setFill];
        [path fill];
    }
    if (fill != nil && (self.kind == CSButtonKindPlain || self.kind == CSButtonKindStudio || self.kind == CSButtonKindPrimary)) {
        // Subtle specular top edge catching light like machined anodized aluminum.
        NSBezierPath *topEdge = [NSBezierPath bezierPath];
        CGFloat inset = CSRadiusMedium * 0.7;
        CGFloat topY = self.isFlipped ? 1.5 : NSMaxY(self.bounds) - 1.5;
        [topEdge moveToPoint:NSMakePoint(inset, topY)];
        [topEdge lineToPoint:NSMakePoint(NSWidth(self.bounds) - inset, topY)];
        topEdge.lineWidth = 1.0;
        [[[NSColor whiteColor] colorWithAlphaComponent:(self.kind == CSButtonKindPrimary ? 0.28 : ([CSTheme isDark] ? 0.08 : 0.5))] setStroke];
        [topEdge stroke];
    }
    if (stroke != nil) {
        path.lineWidth = strokeW;
        [stroke setStroke];
        [path stroke];
    }
}

- (NSColor *)foreground {
    NSColor *color = [CSTheme text];
    if (self.kind == CSButtonKindPrimary && self.isEnabled) {
        color = self.onAccentColor ?: [CSTheme onAccent];
    } else if (self.kind == CSButtonKindStudio && self.isEnabled) {
        color = [CSTheme isDark]
            ? [[self accent] blendedColorWithFraction:0.36 ofColor:[NSColor whiteColor]]
            : [self accent];
    } else if (self.active) {
        color = [self accent];
    }
    return self.isEnabled ? color : [color colorWithAlphaComponent:0.48];
}

- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{ [self drawContents]; }];
}

- (void)drawContents {
    [self drawBackground];

    NSColor *color = [self foreground];
    NSFontWeight symWeight = (self.kind == CSButtonKindStudio) ? NSFontWeightSemibold : NSFontWeightMedium;
    NSImage *icon = self.symbolName != nil
        ? [CSTheme tintedSymbol:self.symbolName pointSize:self.symbolSize weight:symWeight color:color]
        : nil;
    NSFont *drawFont = (self.kind == CSButtonKindStudio)
        ? [NSFont systemFontOfSize:self.font.pointSize weight:NSFontWeightSemibold]
        : self.font;
    NSDictionary *attributes = TextAttributes(drawFont, color);
    NSSize textSize = self.title.length > 0 ? [self.title sizeWithAttributes:attributes] : NSZeroSize;
    CGFloat gap = (icon != nil && textSize.width > 0) ? 6.0 : 0.0;
    CGFloat hintW = [self hintPillWidth];
    CGFloat hintGap = hintW > 0.0 ? 7.0 : 0.0;
    // In a list the icons share a column, so the words line up.
    CGFloat iconWidth = (self.alignsLeft && icon != nil) ? MAX(18.0, icon.size.width) : icon.size.width;
    CGFloat contentWidth = iconWidth + gap + textSize.width + hintGap + hintW;
    CGFloat x = self.alignsLeft ? 11.0 : floor((NSWidth(self.bounds) - contentWidth) / 2.0);

    if (icon != nil) {
        [icon drawInRect:NSMakeRect(x + (iconWidth - icon.size.width) / 2.0, round((NSHeight(self.bounds) - icon.size.height) / 2.0), icon.size.width, icon.size.height)
                fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
    }
    CGFloat baselineY = floor((NSHeight(self.bounds) - textSize.height) / 2.0) - (self.isFlipped ? 0.5 : 0.0);
    if (textSize.width > 0) {
        [self.title drawAtPoint:NSMakePoint(x + iconWidth + gap, baselineY) withAttributes:attributes];
    }
    if (hintW > 0.0) {
        NSFont *hintFont = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
        CGFloat pillX = self.alignsLeft ? (NSWidth(self.bounds) - hintW - 9.0) : (x + iconWidth + gap + textSize.width + hintGap);
        CGFloat pillH = 18.0;
        NSRect pillRect = NSMakeRect(round(pillX), floor((NSHeight(self.bounds) - pillH) / 2.0), hintW, pillH);
        NSColor *pillFill = self.kind == CSButtonKindStudio
            ? [[self accent] colorWithAlphaComponent:[CSTheme isDark] ? 0.22 : 0.14]
            : [CSTheme pillSurface];
        NSColor *hintColor = self.kind == CSButtonKindPrimary
            ? [color colorWithAlphaComponent:0.82]
            : (self.kind == CSButtonKindStudio ? color : [CSTheme mutedText]);
        [pillFill setFill];
        [[NSBezierPath bezierPathWithRoundedRect:pillRect xRadius:4.0 yRadius:4.0] fill];
        NSSize hintSize = [self.hint sizeWithAttributes:@{NSFontAttributeName: hintFont}];
        [self.hint drawAtPoint:NSMakePoint(round(NSMidX(pillRect) - hintSize.width / 2.0),
                                           round(NSMidY(pillRect) - hintSize.height / 2.0))
                withAttributes:TextAttributes(hintFont, hintColor)];
    }
}

- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)drawFocusRingMask {
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:CSRadiusMedium yRadius:CSRadiusMedium] fill];
}

@end

#pragma mark - CSPopUp

@implementation CSPopUp

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        _items = @[];
        self.alignsLeft = YES;
    }
    return self;
}

- (void)setItems:(NSArray<NSString *> *)items {
    _items = [items copy];
    self.selectedIndex = self.selectedIndex;
}

- (void)setSelectedIndex:(NSInteger)index {
    _selectedIndex = MAX(0, MIN(index, (NSInteger)self.items.count - 1));
    self.title = self.items.count > 0 ? self.items[(NSUInteger)_selectedIndex] : @"";
}

- (void)drawContents {
    [super drawContents];
    NSImage *arrow = [CSTheme tintedSymbol:@"chevron.down" pointSize:9.0 weight:NSFontWeightSemibold color:[CSTheme mutedText]];
    [arrow drawInRect:NSMakeRect(NSWidth(self.bounds) - arrow.size.width - 11.0,
                                 round((NSHeight(self.bounds) - arrow.size.height) / 2.0), arrow.size.width, arrow.size.height)
             fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
}

- (void)openMenu {
    NSMenu *menu = [[NSMenu alloc] init];
    [self.items enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(picked:) keyEquivalent:@""];
        item.target = self;
        item.tag = (NSInteger)i;
        item.state = ((NSInteger)i == self.selectedIndex) ? NSControlStateValueOn : NSControlStateValueOff;
        [menu addItem:item];
    }];
    menu.minimumWidth = NSWidth(self.bounds);
    [menu popUpMenuPositioningItem:[menu itemAtIndex:self.selectedIndex]
                        atLocation:NSMakePoint(-8.0, self.isFlipped ? 4.0 : NSHeight(self.bounds) - 4.0)
                            inView:self];
}

- (void)mouseDown:(NSEvent *)event {
    if (self.isEnabled && self.items.count > 0) {
        [self openMenu];
    }
}

- (void)performClick:(id)sender { [self openMenu]; }

- (void)picked:(NSMenuItem *)item {
    self.selectedIndex = item.tag;
    if (self.onSelect != nil) {
        self.onSelect(item.tag);
    }
}

@end

#pragma mark - CSToggle

@implementation CSToggle

+ (instancetype)toggleWithTarget:(nullable id)target action:(nullable SEL)action {
    CSToggle *toggle = [[self alloc] initWithFrame:NSMakeRect(0, 0, 34, 20)];
    toggle.target = target;
    toggle.action = action;
    return toggle;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.bordered = NO;
        self.title = @"";
        [self setButtonType:NSButtonTypeToggle];
        [self setAccessibilityRole:NSAccessibilityCheckBoxRole];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)on { return self.state == NSControlStateValueOn; }
- (void)setOn:(BOOL)on { self.state = on ? NSControlStateValueOn : NSControlStateValueOff; self.needsDisplay = YES; }

- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{ [self drawContents]; }];
}

- (void)drawContents {
    NSRect track = NSMakeRect(0, floor((NSHeight(self.bounds) - 20.0) / 2.0), 34.0, 20.0);
    NSColor *fill = self.on ? (self.accentColor ?: [CSTheme accent]) : [CSTheme border];
    [(self.isEnabled ? fill : [fill colorWithAlphaComponent:fill.alphaComponent * 0.4]) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:track xRadius:10.0 yRadius:10.0] fill];
    NSRect knob = NSMakeRect(self.on ? NSMaxX(track) - 18.0 : 2.0, NSMinY(track) + 2.0, 16.0, 16.0);
    [[NSColor colorWithWhite:1.0 alpha:self.isEnabled ? 1.0 : 0.4] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:knob] fill];
}

- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:10.0 yRadius:10.0] fill]; }

@end

#pragma mark - CSCheck

@implementation CSCheck

+ (instancetype)checkWithTitle:(NSString *)title target:(nullable id)target action:(nullable SEL)action {
    CSCheck *check = [[self alloc] initWithFrame:NSZeroRect];
    [check setButtonType:NSButtonTypeSwitch];
    check.title = title;
    check.target = target;
    check.action = action;
    return check;
}

- (void)drawRect:(NSRect)dirtyRect {
    BOOL on = self.state == NSControlStateValueOn;
    NSRect box = NSMakeRect(0, floor((NSHeight(self.bounds) - 14.0) / 2.0), 14.0, 14.0);
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:box xRadius:4.0 yRadius:4.0];
    [(on ? [CSTheme accent] : [CSTheme border]) setFill];
    [path fill];
    if (on) {
        NSBezierPath *tick = [NSBezierPath bezierPath];
        BOOL flipped = self.isFlipped;
        CGFloat mid = NSMidY(box), s = flipped ? 1.0 : -1.0;
        [tick moveToPoint:NSMakePoint(3.6, mid + 0.4 * s)];
        [tick lineToPoint:NSMakePoint(6.0, mid + 2.8 * s)];
        [tick lineToPoint:NSMakePoint(10.4, mid - 2.8 * s)];
        tick.lineWidth = 1.7;
        tick.lineCapStyle = NSLineCapStyleRound;
        tick.lineJoinStyle = NSLineJoinStyleRound;
        [[CSTheme onAccent] setStroke];
        [tick stroke];
    }
    NSDictionary *attributes = TextAttributes(self.font, [CSTheme text]);
    NSSize size = [self.title sizeWithAttributes:attributes];
    [self.title drawAtPoint:NSMakePoint(21.0, round((NSHeight(self.bounds) - size.height) / 2.0)) withAttributes:attributes];
}

@end

#pragma mark - CSSegments

@implementation CSSegments {
    NSInteger _hoverIndex;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        _labels = @[];
        _hoverIndex = -1;
        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                                                    NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self
                                                          userInfo:nil]];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)setLabels:(NSArray<NSString *> *)labels { _labels = [labels copy]; self.needsDisplay = YES; }
- (void)setSelectedIndex:(NSInteger)index { _selectedIndex = index; self.needsDisplay = YES; }

- (NSFont *)font { return [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium]; }

- (CGFloat)naturalWidthOf:(NSString *)label {
    return ceil([label sizeWithAttributes:@{NSFontAttributeName: [self font]}].width) + 20.0;
}

- (CGFloat)fittingWidth {
    CGFloat total = 0.0;
    for (NSString *label in self.labels) {
        total += [self naturalWidthOf:label];
    }
    return total;
}

- (NSRect)rectForIndex:(NSInteger)index {
    CGFloat extra = (NSWidth(self.bounds) - [self fittingWidth]) / MAX(1.0, (CGFloat)self.labels.count);
    CGFloat x = 0.0;
    for (NSInteger i = 0; i < index; i++) {
        x += [self naturalWidthOf:self.labels[(NSUInteger)i]] + extra;
    }
    return NSMakeRect(x, 0, [self naturalWidthOf:self.labels[(NSUInteger)index]] + extra, NSHeight(self.bounds));
}

- (NSInteger)indexAtEvent:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    for (NSInteger i = 0; i < (NSInteger)self.labels.count; i++) {
        if (NSPointInRect(point, [self rectForIndex:i])) {
            return i;
        }
    }
    return -1;
}

- (void)mouseMoved:(NSEvent *)event { _hoverIndex = [self indexAtEvent:event]; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)event { _hoverIndex = -1; self.needsDisplay = YES; }

- (void)mouseDown:(NSEvent *)event {
    NSInteger index = [self indexAtEvent:event];
    if (index < 0) {
        return;
    }
    self.selectedIndex = index;
    if (self.onSelect != nil) {
        self.onSelect(index);
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{ [self drawContents]; }];
}

- (void)drawContents {
    NSRect trackRect = NSInsetRect(self.bounds, 0.5, 0.5);
    NSBezierPath *trackPath = [NSBezierPath bezierPathWithRoundedRect:trackRect xRadius:CSRadiusMedium yRadius:CSRadiusMedium];
    [[CSTheme pillSurface] setFill];
    [trackPath fill];
    [[CSTheme subtleBorder] setStroke];
    [trackPath stroke];
    NSColor *accent = self.accentColor ?: [CSTheme accent];
    for (NSInteger i = 0; i < (NSInteger)self.labels.count; i++) {
        NSRect rect = [self rectForIndex:i];
        BOOL selected = (i == self.selectedIndex);
        BOOL hovered = (i == _hoverIndex && !selected);
        if (selected || hovered) {
            NSRect pill = NSInsetRect(rect, 2.5, 2.5);
            NSBezierPath *pillPath = [NSBezierPath bezierPathWithRoundedRect:pill xRadius:CSRadiusSmall yRadius:CSRadiusSmall];
            [(selected ? [CSTheme elevatedSurface] : [CSTheme hoverBackground]) setFill];
            [pillPath fill];
            pillPath.lineWidth = 1.0;
            if (selected) {
                [[accent colorWithAlphaComponent:[CSTheme isDark] ? 0.50 : 0.40] setStroke];
            } else {
                [[CSTheme border] setStroke];
            }
            [pillPath stroke];
        }
        NSFont *labelFont = selected
            ? [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold]
            : [self font];
        NSColor *labelColor = selected ? accent : (hovered ? [CSTheme text] : [CSTheme mutedText]);
        NSDictionary *attributes = TextAttributes(labelFont, labelColor);
        NSString *label = self.labels[(NSUInteger)i];
        NSSize size = [label sizeWithAttributes:attributes];
        [label drawAtPoint:NSMakePoint(round(NSMidX(rect) - size.width / 2.0), round(NSMidY(rect) - size.height / 2.0))
            withAttributes:attributes];
    }
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityRadioGroupRole; }
- (id)accessibilityValue {
    return (self.selectedIndex >= 0 && self.selectedIndex < (NSInteger)self.labels.count)
        ? self.labels[(NSUInteger)self.selectedIndex] : nil;
}

@end

#pragma mark - Helpers

@interface CSToastView : NSView
@property (nonatomic, copy) NSString *message;
@end

@implementation CSToastView
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{
        NSRect rect = NSInsetRect(self.bounds, 0.5, 0.5);
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect
                                                             xRadius:15.0 yRadius:15.0];
        [[CSTheme elevatedSurface] setFill];
        [path fill];
        [[CSTheme border] setStroke];
        [path stroke];
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        style.alignment = NSTextAlignmentCenter;
        style.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.message drawInRect:NSInsetRect(self.bounds, 14.0, 7.0) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: [CSTheme text],
            NSParagraphStyleAttributeName: style
        }];
    }];
}
@end

@implementation CSControls

+ (NSTextField *)labelWithString:(NSString *)string size:(CGFloat)size weight:(NSFontWeight)weight color:(NSColor *)color {
    NSTextField *label = [NSTextField labelWithString:string];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

+ (NSView *)fillViewWithFrame:(NSRect)frame color:(NSColor *)color {
    NSView *view = [[NSView alloc] initWithFrame:frame];
    view.wantsLayer = YES;
    view.layer.backgroundColor = color.CGColor;
    return view;
}

+ (void)showToast:(NSString *)message inView:(NSView *)view bottom:(CGFloat)bottom duration:(NSTimeInterval)duration {
    if (view == nil) {
        return;
    }
    for (NSView *old in [view.subviews copy]) {
        if ([old isKindOfClass:[CSToastView class]]) {
            [old removeFromSuperview];
        }
    }
    CGFloat textWidth = [message sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium]}].width;
    CGFloat width = MIN(ceil(textWidth) + 30.0, NSWidth(view.bounds) - 24.0);
    CSToastView *toast = [[CSToastView alloc] initWithFrame:NSMakeRect(floor((NSWidth(view.bounds) - width) / 2.0), bottom, width, 30.0)];
    toast.message = message;
    toast.autoresizingMask = NSViewMinXMargin | NSViewMaxXMargin | NSViewMaxYMargin;
    toast.wantsLayer = YES;
    toast.layer.zPosition = 100;
    [view addSubview:toast];
    __weak CSToastView *weakToast = toast;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CSToastView *strongToast = weakToast;
        if (strongToast == nil) {
            return;
        }
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.18;
            strongToast.animator.alphaValue = 0.0;
        } completionHandler:^{
            [strongToast removeFromSuperview];
        }];
    });
}

@end
