#import "ColorInspectorView.h"
#import "CSColorFormatter.h"
#import "CSTheme.h"
#import <QuartzCore/QuartzCore.h>

@interface ColorInspectorView ()

@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSButton *lockStatusButton;
@property (nonatomic, strong) NSView *swatch;
@property (nonatomic, strong) NSTextField *hexLabel;
@property (nonatomic, strong) NSTextField *rgbLabel;
@property (nonatomic, strong) NSTextField *hsbLabel;
@property (nonatomic, strong) NSTextField *hslLabel;
@property (nonatomic, strong) NSButton *hexCopyButton;
@property (nonatomic, strong) NSButton *rgbCopyButton;
@property (nonatomic, strong, nullable, readwrite) NSColor *currentColor;
@property (nonatomic, readwrite) BOOL isLocked;
@property (nonatomic) BOOL draggingHeader;
@property (nonatomic) BOOL draggingChildWindow;
@property (nonatomic) NSPoint dragStartInSuperview;
@property (nonatomic) NSPoint initialOrigin;

@end

@implementation ColorInspectorView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        [self build];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow {
    return NO;
}

- (void)build {
    self.wantsLayer = YES;
    self.layer.backgroundColor = [CSTheme elevatedSurface].CGColor;
    self.layer.cornerRadius = CSRadiusLarge;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [CSTheme border].CGColor;
    self.layer.masksToBounds = YES;

    self.titleLabel = [NSTextField labelWithString:@"Color inspector"];
    self.titleLabel.font = [NSFont systemFontOfSize:12.0 weight:NSFontWeightSemibold];
    self.titleLabel.textColor = [CSTheme text];
    self.titleLabel.frame = NSMakeRect(12, 126, 120, 16);
    [self addSubview:self.titleLabel];

    self.lockStatusButton = [NSButton buttonWithTitle:@"Click to lock" target:self action:@selector(lockBadgeClicked:)];
    self.lockStatusButton.bordered = NO;
    self.lockStatusButton.wantsLayer = YES;
    self.lockStatusButton.layer.cornerRadius = CSRadiusSmall;
    self.lockStatusButton.layer.borderWidth = 1.0;
    self.lockStatusButton.font = [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium];
    self.lockStatusButton.frame = NSMakeRect(136, 124, 92, 20);
    [self addSubview:self.lockStatusButton];

    NSView *divider = [[NSView alloc] initWithFrame:NSMakeRect(0, 118, 240, 1)];
    divider.wantsLayer = YES;
    divider.layer.backgroundColor = [CSTheme subtleBorder].CGColor;
    [self addSubview:divider];

    self.swatch = [[NSView alloc] initWithFrame:NSMakeRect(12, 56, 48, 48)];
    self.swatch.wantsLayer = YES;
    self.swatch.layer.cornerRadius = CSRadiusMedium;
    self.swatch.layer.borderWidth = 1.0;
    self.swatch.layer.borderColor = [CSTheme border].CGColor;
    self.swatch.layer.backgroundColor = [[NSColor clearColor] CGColor];
    [self addSubview:self.swatch];

    self.hexLabel = [self valueLabelWithFrame:NSMakeRect(68, 92, 160, 18)
                                         font:[NSFont monospacedDigitSystemFontOfSize:14 weight:NSFontWeightBold]];
    self.rgbLabel = [self valueLabelWithFrame:NSMakeRect(68, 76, 160, 14)
                                         font:[NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightMedium]];
    self.hsbLabel = [self valueLabelWithFrame:NSMakeRect(68, 62, 160, 14)
                                         font:[NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightRegular]];
    self.hslLabel = [self valueLabelWithFrame:NSMakeRect(68, 48, 160, 14)
                                         font:[NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightRegular]];

    self.hexCopyButton = [self copyButtonWithTitle:@"Copy HEX" action:@selector(copyHex:)];
    self.hexCopyButton.frame = NSMakeRect(12, 12, 104, 26);
    if (@available(macOS 11.0, *)) {
        self.hexCopyButton.bezelColor = [CSTheme accent];
    }
    self.rgbCopyButton = [self copyButtonWithTitle:@"Copy RGB" action:@selector(copyRGB:)];
    self.rgbCopyButton.frame = NSMakeRect(124, 12, 104, 26);
    [self addSubview:self.hexCopyButton];
    [self addSubview:self.rgbCopyButton];

    [self updateLockUI];
    [self updateWithColor:nil];
}

- (void)lockBadgeClicked:(id)sender {
    if (self.onToggleLock != nil) {
        self.onToggleLock();
    } else if (self.isLocked) {
        [self setLocked:NO animated:YES];
    }
}

- (void)updateLockUI {
    NSString *symName = self.isLocked ? @"lock.fill" : @"lock.open";
    NSImage *symImg = [NSImage imageWithSystemSymbolName:symName accessibilityDescription:@"Lock status"];
    if (symImg != nil) {
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:9.5 weight:NSFontWeightMedium];
        self.lockStatusButton.image = [symImg imageWithSymbolConfiguration:cfg] ?: symImg;
        self.lockStatusButton.imagePosition = NSImageLeading;
    }
    if (self.isLocked) {
        self.lockStatusButton.title = @"Locked";
        self.lockStatusButton.contentTintColor = [CSTheme onAccent];
        self.lockStatusButton.layer.backgroundColor = [CSTheme accent].CGColor;
        self.lockStatusButton.layer.borderColor = [CSTheme accent].CGColor;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [CSTheme border].CGColor;
        self.swatch.layer.borderWidth = 1.5;
        self.swatch.layer.borderColor = [CSTheme accent].CGColor;
    } else {
        self.lockStatusButton.title = @"Click to lock";
        self.lockStatusButton.contentTintColor = [CSTheme mutedText];
        self.lockStatusButton.layer.backgroundColor = [CSTheme pillSurface].CGColor;
        self.lockStatusButton.layer.borderColor = [CSTheme border].CGColor;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [CSTheme border].CGColor;
        self.swatch.layer.borderWidth = 1.0;
        self.swatch.layer.borderColor = [CSTheme border].CGColor;
    }
}

- (void)setLocked:(BOOL)locked animated:(BOOL)animated {
    _isLocked = locked;
    [self updateLockUI];
    if (animated) {
        [self playLockAnimation:locked];
    }
}

- (void)playLockAnimation:(BOOL)locking {
    (void)locking;
    if ([[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion]) {
        return;
    }
    NSRect f = self.swatch.bounds;
    CGFloat cx = NSWidth(f) * 0.5;
    CGFloat cy = NSHeight(f) * 0.5;
    CATransform3D startTransform = CATransform3DIdentity;
    startTransform = CATransform3DTranslate(startTransform, cx, cy, 0.0);
    startTransform = CATransform3DScale(startTransform, 0.96, 0.96, 1.0);
    startTransform = CATransform3DTranslate(startTransform, -cx, -cy, 0.0);

    CABasicAnimation *settle = [CABasicAnimation animationWithKeyPath:@"transform"];
    settle.fromValue = [NSValue valueWithCATransform3D:startTransform];
    settle.toValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];
    settle.duration = 0.16;
    settle.timingFunction = [CSTheme easeOutCurve];
    [self.swatch.layer addAnimation:settle forKey:@"lockSettle"];
}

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
    if (!self.draggingHeader) {
        [super mouseDragged:event];
        return;
    }
    if (self.draggingChildWindow && self.window != nil) {
        NSPoint current = [NSEvent mouseLocation];
        CGFloat dx = current.x - self.dragStartInSuperview.x;
        CGFloat dy = current.y - self.dragStartInSuperview.y;
        [self.window setFrameOrigin:NSMakePoint(self.initialOrigin.x + dx, self.initialOrigin.y + dy)];
        return;
    }
    if (self.superview == nil) {
        [super mouseDragged:event];
        return;
    }
    NSPoint current = [self.superview convertPoint:event.locationInWindow fromView:nil];
    CGFloat dx = current.x - self.dragStartInSuperview.x;
    CGFloat dy = current.y - self.dragStartInSuperview.y;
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

- (NSTextField *)valueLabelWithFrame:(NSRect)frame font:(NSFont *)font {
    NSTextField *label = [NSTextField labelWithString:@"—"];
    label.font = font;
    label.textColor = [CSTheme text];
    label.frame = frame;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:label];
    return label;
}

- (NSButton *)copyButtonWithTitle:(NSString *)title action:(SEL)action {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.bezelStyle = NSBezelStyleRounded;
    button.controlSize = NSControlSizeSmall;
    button.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightSemibold];
    return button;
}

- (void)updateWithColor:(NSColor *)color {
    self.currentColor = color;
    BOOL hasColor = color != nil;
    self.hexCopyButton.enabled = hasColor;
    self.rgbCopyButton.enabled = hasColor;

    if (!hasColor) {
        self.swatch.layer.backgroundColor = [[NSColor clearColor] CGColor];
        self.hexLabel.stringValue = @"Hover the image";
        self.rgbLabel.stringValue = @"Click to lock colour";
        self.hsbLabel.stringValue = @"";
        self.hslLabel.stringValue = @"";
        return;
    }

    self.swatch.layer.backgroundColor = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]].CGColor;
    self.hexLabel.stringValue = [CSColorFormatter hexStringFromColor:color];
    self.rgbLabel.stringValue = [CSColorFormatter rgbStringFromColor:color];
    self.hsbLabel.stringValue = [CSColorFormatter hsbStringFromColor:color];
    self.hslLabel.stringValue = [CSColorFormatter hslStringFromColor:color];
}

- (void)copyHex:(NSButton *)sender {
    if (self.currentColor == nil) {
        return;
    }
    [self copyString:[CSColorFormatter hexStringFromColor:self.currentColor] button:sender restoreTitle:@"Copy HEX"];
}

- (void)copyRGB:(NSButton *)sender {
    if (self.currentColor == nil) {
        return;
    }
    [self copyString:[CSColorFormatter rgbStringFromColor:self.currentColor] button:sender restoreTitle:@"Copy RGB"];
}

- (void)copyString:(NSString *)string button:(NSButton *)button restoreTitle:(NSString *)restoreTitle {
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:string forType:NSPasteboardTypeString];

    button.title = @"Copied!";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        button.title = restoreTitle;
    });
}

@end
