#import "VideoCropOverlayView.h"
#import "CSTheme.h"

static const CGFloat kMinCrop = 32.0;

@implementation VideoCropOverlayView {
    CGRect _box;          // unrounded, so slow drags do not lose movement
    CGRect _startBox;
    NSPoint _startPoint;  // source pixels
    int _dirX, _dirY;     // which edges move: -1 left/top, 1 right/bottom, 0 neither
    BOOL _dragging, _moving, _drawing;
}

- (instancetype)initWithFrame:(NSRect)frame videoSize:(NSSize)videoSize {
    if ((self = [super initWithFrame:frame])) {
        _videoSize = videoSize;
        [self reset];
        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseMoved | NSTrackingCursorUpdate |
                                                                    NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self userInfo:nil]];
    }
    return self;
}

// Without this, dragging the crop box moves the window instead.
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (BOOL)isFlipped { return YES; }

#pragma mark State

- (void)setVideoSize:(NSSize)videoSize {
    _videoSize = videoSize;
    [self reset];
}

- (void)reset {
    _aspectRatio = 0.0;
    _box = CGRectMake(0, 0, self.videoSize.width, self.videoSize.height);
    self.needsDisplay = YES;
}

- (CGRect)cropRect {
    // Encoders need even sizes.
    CGFloat maxW = floor(self.videoSize.width / 2.0) * 2.0, maxH = floor(self.videoSize.height / 2.0) * 2.0;
    CGFloat w = MIN(MAX(round(_box.size.width / 2.0) * 2.0, MIN(kMinCrop, maxW)), maxW);
    CGFloat h = MIN(MAX(round(_box.size.height / 2.0) * 2.0, MIN(kMinCrop, maxH)), maxH);
    CGFloat x = MIN(MAX(round(_box.origin.x / 2.0) * 2.0, 0.0), maxW - w);
    CGFloat y = MIN(MAX(round(_box.origin.y / 2.0) * 2.0, 0.0), maxH - h);
    return CGRectMake(x, y, w, h);
}

- (void)setCropRect:(CGRect)rect {
    CGRect full = CGRectMake(0, 0, self.videoSize.width, self.videoSize.height);
    CGRect clipped = CGRectIntersection(rect, full);
    _box = (CGRectIsEmpty(clipped) || rect.size.width < 2.0) ? full : clipped;
    self.needsDisplay = YES;
}

- (BOOL)isCropped {
    CGRect crop = self.cropRect;
    return self.videoSize.width - crop.size.width >= 2.0 || self.videoSize.height - crop.size.height >= 2.0;
}

- (void)setAspectRatio:(CGFloat)ratio {
    _aspectRatio = ratio;
    if (ratio > 0.0) {
        // Largest box of this shape around the current centre.
        CGFloat w = self.videoSize.width, h = w / ratio;
        if (h > self.videoSize.height) {
            h = self.videoSize.height;
            w = h * ratio;
        }
        CGFloat x = MIN(MAX(CGRectGetMidX(_box) - w / 2.0, 0.0), self.videoSize.width - w);
        CGFloat y = MIN(MAX(CGRectGetMidY(_box) - h / 2.0, 0.0), self.videoSize.height - h);
        _box = CGRectMake(x, y, w, h);
    }
    self.needsDisplay = YES;
    if (self.onChange != nil) {
        self.onChange();
    }
}

#pragma mark Geometry

- (NSRect)videoFrame {
    if (self.videoSize.width < 1.0 || self.videoSize.height < 1.0) {
        return NSZeroRect;
    }
    CGFloat scale = MIN(NSWidth(self.bounds) / self.videoSize.width, NSHeight(self.bounds) / self.videoSize.height);
    CGFloat w = self.videoSize.width * scale, h = self.videoSize.height * scale;
    return NSMakeRect((NSWidth(self.bounds) - w) / 2.0, (NSHeight(self.bounds) - h) / 2.0, w, h);
}

- (CGFloat)scale {
    return self.videoSize.width > 0.0 ? MAX(0.0001, NSWidth(self.videoFrame) / self.videoSize.width) : 1.0;
}

- (NSRect)boxInView {
    NSRect frame = self.videoFrame;
    CGFloat s = [self scale];
    return NSMakeRect(NSMinX(frame) + _box.origin.x * s, NSMinY(frame) + _box.origin.y * s, _box.size.width * s, _box.size.height * s);
}

- (NSPoint)sourcePointForEvent:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    NSRect frame = self.videoFrame;
    CGFloat s = [self scale];
    return NSMakePoint((p.x - NSMinX(frame)) / s, (p.y - NSMinY(frame)) / s);
}

/// Sets the moving edges for a point in the view. Returns NO when the point is not on an edge.
- (BOOL)edgesAtPoint:(NSPoint)p dirX:(int *)dx dirY:(int *)dy {
    NSRect box = [self boxInView];
    CGFloat reach = 9.0;
    if (!NSPointInRect(p, NSInsetRect(box, -reach, -reach))) {
        return NO;
    }
    *dx = fabs(p.x - NSMinX(box)) <= reach ? -1 : (fabs(p.x - NSMaxX(box)) <= reach ? 1 : 0);
    *dy = fabs(p.y - NSMinY(box)) <= reach ? -1 : (fabs(p.y - NSMaxY(box)) <= reach ? 1 : 0);
    return *dx != 0 || *dy != 0;
}

#pragma mark Mouse

- (void)cursorUpdate:(NSEvent *)event { [self mouseMoved:event]; }
- (void)mouseMoved:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    int dx = 0, dy = 0;
    if ([self edgesAtPoint:p dirX:&dx dirY:&dy]) {
        [(dx != 0 && dy != 0 ? [NSCursor crosshairCursor]
                             : (dx != 0 ? [NSCursor resizeLeftRightCursor] : [NSCursor resizeUpDownCursor])) set];
    } else {
        [(NSPointInRect(p, [self boxInView]) && self.isCropped ? [NSCursor openHandCursor] : [NSCursor crosshairCursor]) set];
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    _startPoint = [self sourcePointForEvent:event];
    _startBox = _box;
    _dragging = YES;
    _moving = _drawing = NO;
    if (![self edgesAtPoint:p dirX:&_dirX dirY:&_dirY]) {
        // Inside an existing crop: move it. Anywhere else, including the untouched full frame: draw a new one.
        _moving = NSPointInRect(p, [self boxInView]) && self.isCropped;
        _drawing = !_moving;
    }
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_dragging) {
        return;
    }
    NSPoint p = [self sourcePointForEvent:event];
    CGFloat dx = p.x - _startPoint.x, dy = p.y - _startPoint.y;
    CGFloat W = self.videoSize.width, H = self.videoSize.height;

    if (_moving) {
        CGRect box = _startBox;
        box.origin.x = MIN(MAX(box.origin.x + dx, 0.0), W - box.size.width);
        box.origin.y = MIN(MAX(box.origin.y + dy, 0.0), H - box.size.height);
        CGFloat snap = 6.0 / [self scale];
        if (fabs(CGRectGetMidX(box) - W / 2.0) < snap) { box.origin.x = (W - box.size.width) / 2.0; }
        if (fabs(CGRectGetMidY(box) - H / 2.0) < snap) { box.origin.y = (H - box.size.height) / 2.0; }
        _box = box;
    } else {
        CGRect start = _startBox;
        int dirX = _dirX, dirY = _dirY;
        if (_drawing) {
            if (fabs(dx) * [self scale] < 4.0 || fabs(dy) * [self scale] < 4.0) {
                return;
            }
            start = CGRectMake(MIN(MAX(_startPoint.x, 0.0), W), MIN(MAX(_startPoint.y, 0.0), H), 0, 0);
            dirX = dx < 0 ? -1 : 1;
            dirY = dy < 0 ? -1 : 1;
        }
        // The opposite edge stays put; the box may grow until it hits the frame.
        CGFloat roomX = dirX > 0 ? W - start.origin.x : (dirX < 0 ? CGRectGetMaxX(start) : 2.0 * MIN(CGRectGetMidX(start), W - CGRectGetMidX(start)));
        CGFloat roomY = dirY > 0 ? H - start.origin.y : (dirY < 0 ? CGRectGetMaxY(start) : 2.0 * MIN(CGRectGetMidY(start), H - CGRectGetMidY(start)));
        CGFloat w = MIN(MAX(start.size.width + dirX * dx, kMinCrop), dirX == 0 ? start.size.width : roomX);
        CGFloat h = MIN(MAX(start.size.height + dirY * dy, kMinCrop), dirY == 0 ? start.size.height : roomY);
        CGFloat ratio = self.aspectRatio;
        BOOL locked = ratio > 0.0;
        if (locked) {
            w = dirX == 0 ? h * ratio : (dirY == 0 ? w : MAX(w, h * ratio));
            w = MIN(w, MIN(roomX, roomY * ratio));
            h = w / ratio;
        }
        CGFloat x = dirX > 0 ? start.origin.x : (dirX < 0 ? CGRectGetMaxX(start) - w : (locked ? CGRectGetMidX(start) - w / 2.0 : start.origin.x));
        CGFloat y = dirY > 0 ? start.origin.y : (dirY < 0 ? CGRectGetMaxY(start) - h : (locked ? CGRectGetMidY(start) - h / 2.0 : start.origin.y));
        _box = CGRectMake(x, y, w, h);
    }
    self.needsDisplay = YES;
    if (self.onChange != nil) {
        self.onChange();
    }
}

- (void)mouseUp:(NSEvent *)event {
    _dragging = NO;
    self.needsDisplay = YES;
    if (self.onChange != nil) {
        self.onChange();
    }
}

#pragma mark Drawing

- (void)drawRect:(NSRect)dirtyRect {
    NSRect frame = self.videoFrame;
    NSRect box = [self backingAlignedRect:[self boxInView] options:NSAlignAllEdgesNearest];
    NSBezierPath *shade = [NSBezierPath bezierPathWithRect:frame];
    [shade appendBezierPathWithRect:box];
    shade.windingRule = NSWindingRuleEvenOdd;
    [[NSColor colorWithWhite:0.0 alpha:0.6] setFill];
    [shade fill];

    if (_dragging) {
        [[NSColor colorWithWhite:1.0 alpha:0.35] setFill];
        for (int i = 1; i < 3; i++) {
            NSRectFillUsingOperation(NSMakeRect(NSMinX(box) + NSWidth(box) * i / 3.0, NSMinY(box), 1.0, NSHeight(box)), NSCompositingOperationSourceOver);
            NSRectFillUsingOperation(NSMakeRect(NSMinX(box), NSMinY(box) + NSHeight(box) * i / 3.0, NSWidth(box), 1.0), NSCompositingOperationSourceOver);
        }
    }

    NSColor *accent = [CSTheme videoAccent];
    [accent setStroke];
    NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(box, 0.75, 0.75)];
    border.lineWidth = 1.5;
    [border stroke];

    // Handles sit inside the box so they stay visible when it fills the frame.
    CGFloat arm = MIN(18.0, MIN(NSWidth(box), NSHeight(box)) * 0.3), thick = 4.0;
    [accent setFill];
    for (int right = 0; right < 2; right++) {
        for (int bottom = 0; bottom < 2; bottom++) {
            CGFloat x = right ? NSMaxX(box) : NSMinX(box), y = bottom ? NSMaxY(box) : NSMinY(box);
            NSRectFill(NSMakeRect(right ? x - arm : x, bottom ? y - thick : y, arm, thick));
            NSRectFill(NSMakeRect(right ? x - thick : x, bottom ? y - arm : y, thick, arm));
        }
    }
    NSRectFill(NSMakeRect(NSMidX(box) - arm / 2.0, NSMinY(box), arm, thick));
    NSRectFill(NSMakeRect(NSMidX(box) - arm / 2.0, NSMaxY(box) - thick, arm, thick));
    NSRectFill(NSMakeRect(NSMinX(box), NSMidY(box) - arm / 2.0, thick, arm));
    NSRectFill(NSMakeRect(NSMaxX(box) - thick, NSMidY(box) - arm / 2.0, thick, arm));
}

@end
