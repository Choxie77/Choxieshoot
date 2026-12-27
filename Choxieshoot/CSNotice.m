#import "CSNotice.h"
#import "CSControls.h"
#import "CSImageOutput.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"

static NSPanel *gPanel = nil;
static NSUInteger gGeneration = 0;

static void DismissAfter(NSTimeInterval seconds) {
    NSUInteger generation = ++gGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (generation == gGeneration) {
            [CSNotice dismiss];
        }
    });
}

@interface CSNoticeView : NSView <NSDraggingSource>
@property (nonatomic, strong, nullable) NSImage *image;
@property (nonatomic, strong, nullable) NSURL *fileURL;
@property (nonatomic, copy, nullable) dispatch_block_t onOpen;
@property (nonatomic, copy) NSString *message;
@end

@implementation CSNoticeView {
    BOOL _hovered;
    BOOL _dragging;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self userInfo:nil]];
    }
    return self;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }

- (NSRect)imageRect {
    return NSMakeRect(8.0, 34.0, NSWidth(self.bounds) - 16.0, NSHeight(self.bounds) - 42.0);
}

- (void)drawRect:(NSRect)dirtyRect {
    [CSTheme drawForView:self block:^{
        NSBezierPath *card = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5)
                                                             xRadius:CSRadiusLarge yRadius:CSRadiusLarge];
        [[CSTheme hudSurface] setFill];
        [card fill];
        [[CSTheme hudBorder] setStroke];
        card.lineWidth = 1.0;
        [card stroke];

        if (self.image != nil) {
            NSRect area = [self imageRect];
            CGFloat scale = MIN(MIN(NSWidth(area) / self.image.size.width, NSHeight(area) / self.image.size.height), 1.0);
            NSSize size = NSMakeSize(self.image.size.width * scale, self.image.size.height * scale);
            NSRect target = NSMakeRect(NSMidX(area) - size.width / 2.0, NSMidY(area) - size.height / 2.0, size.width, size.height);
            [NSGraphicsContext saveGraphicsState];
            [[NSBezierPath bezierPathWithRoundedRect:target xRadius:4.0 yRadius:4.0] addClip];
            [self.image drawInRect:target fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
            [NSGraphicsContext restoreGraphicsState];
        }
        NSString *text = (_hovered && self.onOpen != nil) ? @"Click to edit, or drag it out" : self.message;
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        style.alignment = NSTextAlignmentCenter;
        style.lineBreakMode = NSLineBreakByTruncatingTail;
        [text drawInRect:NSMakeRect(12.0, 9.0, NSWidth(self.bounds) - 24.0, 17.0) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium],
            NSForegroundColorAttributeName: [NSColor whiteColor],
            NSParagraphStyleAttributeName: style
        }];
    }];
}

- (void)mouseEntered:(NSEvent *)event {
    _hovered = YES;
    gGeneration++;  // Stay while the pointer is here.
    self.needsDisplay = YES;
}
- (void)mouseExited:(NSEvent *)event {
    _hovered = NO;
    self.needsDisplay = YES;
    DismissAfter(1.5);
}

- (void)mouseDown:(NSEvent *)event { _dragging = NO; }

- (void)mouseDragged:(NSEvent *)event {
    if (_dragging || self.image == nil) {
        return;
    }
    _dragging = YES;
    NSURL *url = self.fileURL;
    if (url == nil) {
        NSURL *folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"Choxieshoot Clipboard"];
        [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        url = [folder URLByAppendingPathComponent:[CSPrefs newFileNameWithExtension:[CSPrefs imageExtension]]];
        if (![CSImageOutput writeImage:self.image toURL:url error:nil]) {
            return;
        }
        self.fileURL = url;
    }
    NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:url];
    [item setDraggingFrame:[self imageRect] contents:self.image];
    [self beginDraggingSessionWithItems:@[item] event:event source:self];
}

- (void)mouseUp:(NSEvent *)event {
    if (!_dragging && self.onOpen != nil) {
        dispatch_block_t block = self.onOpen;
        [CSNotice dismiss];
        block();
    }
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    return NSDragOperationCopy;
}

- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)operation {
    operation != NSDragOperationNone ? [CSNotice dismiss] : DismissAfter(3.0);
}

@end

@implementation CSNotice

+ (void)presentView:(CSNoticeView *)view for:(NSTimeInterval)seconds {
    [self dismiss];
    NSScreen *screen = [NSScreen mainScreen];
    for (NSScreen *candidate in [NSScreen screens]) {
        if (NSPointInRect([NSEvent mouseLocation], candidate.frame)) {
            screen = candidate;
        }
    }
    NSRect visible = screen.visibleFrame;
    NSPoint origin = NSMakePoint(NSMaxX(visible) - NSWidth(view.frame) - 16.0, NSMinY(visible) + 16.0);
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:(NSRect){origin, view.frame.size}
                                                styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                  backing:NSBackingStoreBuffered defer:NO];
    panel.level = NSPopUpMenuWindowLevel + 1;
    panel.hidesOnDeactivate = NO;
    panel.releasedWhenClosed = NO;
    panel.opaque = NO;
    panel.backgroundColor = [NSColor clearColor];
    panel.hasShadow = YES;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    panel.contentView = view;
    [panel orderFrontRegardless];
    gPanel = panel;
    DismissAfter(seconds);
}

+ (void)showMessage:(NSString *)message {
    CGFloat width = [message sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.0 weight:NSFontWeightMedium]}].width;
    CSNoticeView *view = [[CSNoticeView alloc] initWithFrame:NSMakeRect(0, 0, MIN(420.0, ceil(width) + 36.0), 35.0)];
    view.message = message;
    [self presentView:view for:3.2];
}

+ (void)showImage:(NSImage *)image message:(NSString *)message fileURL:(nullable NSURL *)fileURL onOpen:(dispatch_block_t)onOpen {
    CSNoticeView *view = [[CSNoticeView alloc] initWithFrame:NSMakeRect(0, 0, 216.0, 162.0)];
    view.image = image;
    view.message = message;
    view.fileURL = fileURL;
    view.onOpen = onOpen;
    [self presentView:view for:4.5];
}

+ (void)dismiss {
    gGeneration++;
    NSPanel *panel = gPanel;
    gPanel = nil;
    if (panel != nil) {
        [panel orderOut:nil];
        // The click that dismissed it may still be in flight.
        dispatch_async(dispatch_get_main_queue(), ^{ [panel close]; });
    }
}

@end
