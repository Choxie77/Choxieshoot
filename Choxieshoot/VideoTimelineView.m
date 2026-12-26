#import "VideoTimelineView.h"
#import "CSTheme.h"

static const NSTimeInterval kMinPiece = 0.04;

@interface CSCutList ()
@property (nonatomic, copy) NSArray<NSNumber *> *edges;    // count + 1 times, from 0 to duration
@property (nonatomic, copy) NSArray<NSNumber *> *removed;  // one flag per piece
@end

@implementation CSCutList

+ (instancetype)listWithEdges:(NSArray<NSNumber *> *)edges removed:(NSArray<NSNumber *> *)removed {
    CSCutList *list = [[CSCutList alloc] init];
    list.edges = edges;
    list.removed = removed;
    return list;
}

+ (instancetype)wholeClipOfDuration:(NSTimeInterval)duration {
    return [self listWithEdges:@[@0.0, @(MAX(0.05, duration))] removed:@[@NO]];
}

- (NSTimeInterval)duration { return self.edges.lastObject.doubleValue; }
- (NSInteger)count { return (NSInteger)self.removed.count; }
- (NSTimeInterval)startOfPiece:(NSInteger)index { return self.edges[(NSUInteger)index].doubleValue; }
- (NSTimeInterval)endOfPiece:(NSInteger)index { return self.edges[(NSUInteger)index + 1].doubleValue; }
- (BOOL)isPieceRemoved:(NSInteger)index { return self.removed[(NSUInteger)index].boolValue; }

- (NSInteger)pieceAtTime:(NSTimeInterval)time {
    for (NSInteger i = 0; i < self.count; i++) {
        if (time < [self endOfPiece:i]) {
            return i;
        }
    }
    return self.count - 1;
}

- (BOOL)isEdited { return [self.removed containsObject:@YES]; }

- (NSTimeInterval)keptDuration {
    NSTimeInterval total = 0.0;
    for (NSInteger i = 0; i < self.count; i++) {
        if (![self isPieceRemoved:i]) {
            total += [self endOfPiece:i] - [self startOfPiece:i];
        }
    }
    return total;
}

- (NSArray<NSValue *> *)keptRanges {
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    for (NSInteger i = 0; i < self.count; i++) {
        if ([self isPieceRemoved:i]) {
            continue;
        }
        NSTimeInterval start = [self startOfPiece:i];
        // Pieces that touch are exported as one, so a split on its own changes nothing.
        while (i + 1 < self.count && ![self isPieceRemoved:i + 1]) {
            i++;
        }
        CMTimeRange range = CMTimeRangeFromTimeToTime(CMTimeMakeWithSeconds(start, 60000),
                                                      CMTimeMakeWithSeconds([self endOfPiece:i], 60000));
        [ranges addObject:[NSValue valueWithCMTimeRange:range]];
    }
    return ranges;
}

- (NSTimeInterval)nextKeptTimeFrom:(NSTimeInterval)time {
    for (NSInteger i = [self pieceAtTime:time]; i < self.count; i++) {
        if (![self isPieceRemoved:i]) {
            return MAX(time, [self startOfPiece:i]);
        }
    }
    return NAN;
}

- (NSTimeInterval)firstKeptTime {
    NSTimeInterval time = [self nextKeptTimeFrom:0.0];
    return isnan(time) ? 0.0 : time;
}

- (nullable CSCutList *)splitAt:(NSTimeInterval)time {
    NSInteger index = [self pieceAtTime:time];
    if (time - [self startOfPiece:index] < kMinPiece || [self endOfPiece:index] - time < kMinPiece) {
        return nil;
    }
    NSMutableArray *edges = [self.edges mutableCopy];
    NSMutableArray *removed = [self.removed mutableCopy];
    [edges insertObject:@(time) atIndex:(NSUInteger)index + 1];
    [removed insertObject:removed[(NSUInteger)index] atIndex:(NSUInteger)index];
    return [CSCutList listWithEdges:edges removed:removed];
}

- (nullable CSCutList *)settingPiece:(NSInteger)index removed:(BOOL)flag {
    if (index < 0 || index >= self.count || [self isPieceRemoved:index] == flag) {
        return nil;
    }
    NSMutableArray *removed = [self.removed mutableCopy];
    removed[(NSUInteger)index] = @(flag);
    CSCutList *list = [CSCutList listWithEdges:self.edges removed:removed];
    return list.keptDuration >= kMinPiece ? list : nil;
}

- (nullable CSCutList *)removingFrom:(NSTimeInterval)start to:(NSTimeInterval)end {
    start = MAX(0.0, start);
    end = MIN(self.duration, end);
    if (end - start < kMinPiece) {
        return nil;
    }
    CSCutList *list = [self splitAt:start] ?: self;
    list = [list splitAt:end] ?: list;
    NSMutableArray *removed = [list.removed mutableCopy];
    for (NSInteger i = 0; i < list.count; i++) {
        NSTimeInterval middle = ([list startOfPiece:i] + [list endOfPiece:i]) / 2.0;
        if (middle > start && middle < end) {
            removed[(NSUInteger)i] = @YES;
        }
    }
    CSCutList *result = [[CSCutList listWithEdges:list.edges removed:removed] tidied];
    return result.keptDuration >= kMinPiece ? result : nil;
}

- (CSCutList *)movingEdge:(NSInteger)index to:(NSTimeInterval)time {
    NSMutableArray *edges = [self.edges mutableCopy];
    NSTimeInterval low = [self startOfPiece:index - 1];
    NSTimeInterval high = [self endOfPiece:index];
    edges[(NSUInteger)index] = @(MIN(MAX(time, low), high));
    CSCutList *moved = [CSCutList listWithEdges:edges removed:self.removed];
    return moved.keptDuration >= kMinPiece ? moved : self;
}

- (CSCutList *)tidied {
    NSMutableArray<NSNumber *> *edges = [NSMutableArray arrayWithObject:@0.0];
    NSMutableArray *removed = [NSMutableArray array];
    for (NSInteger i = 0; i < self.count; i++) {
        BOOL sliver = [self endOfPiece:i] - edges.lastObject.doubleValue < kMinPiece;
        BOOL joinsRemoved = [self isPieceRemoved:i] && [removed.lastObject boolValue];
        if (removed.count > 0 && (sliver || joinsRemoved)) {
            edges[edges.count - 1] = @([self endOfPiece:i]);
        } else if (!sliver) {
            [edges addObject:@([self endOfPiece:i])];
            [removed addObject:@([self isPieceRemoved:i])];
        }
    }
    return [CSCutList listWithEdges:edges removed:removed];
}

@end

#pragma mark - VideoTimelineView

typedef NS_ENUM(NSInteger, CSTimelineDrag) {
    CSTimelineDragNone = 0,
    CSTimelineDragScrub,
    CSTimelineDragEdge,
    CSTimelineDragRange
};

static const CGFloat kInset = 10.0;
static const CGFloat kRuler = 18.0;

@implementation VideoTimelineView {
    CALayer *_playhead;
    NSMutableDictionary<NSNumber *, id> *_thumbnails;  // slot -> CGImage
    AVAssetImageGenerator *_generator;
    AVAsset *_asset;
    CGFloat _thumbnailWidth;
    NSInteger _slots;

    CSTimelineDrag _drag;
    NSInteger _dragEdge;
    CSCutList *_cutsAtDragStart;
    NSPoint _downPoint;
    BOOL _moved;
    NSTimeInterval _rangeStart, _rangeEnd;
    NSTimeInterval _playheadAtDown;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        _cuts = [CSCutList wholeClipOfDuration:1.0];
        _selectedPiece = -1;
        _thumbnails = [NSMutableDictionary dictionary];
        self.wantsLayer = YES;
        _playhead = [CALayer layer];
        _playhead.backgroundColor = [CSTheme text].CGColor;
        _playhead.cornerRadius = 1.0;
        _playhead.zPosition = 10;
        [self.layer addSublayer:_playhead];
        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                           options:(NSTrackingMouseMoved | NSTrackingCursorUpdate |
                                                                    NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                             owner:self userInfo:nil]];
        [self setAccessibilityLabel:@"Timeline"];
    }
    return self;
}

// Without this, dragging anywhere on the strip moves the window instead.
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

#pragma mark Geometry

- (NSRect)stripRect {
    return NSMakeRect(kInset, 4.0, MAX(10.0, NSWidth(self.bounds) - kInset * 2.0), NSHeight(self.bounds) - kRuler - 6.0);
}

- (CGFloat)xForTime:(NSTimeInterval)time {
    NSRect strip = [self stripRect];
    return NSMinX(strip) + (time / self.cuts.duration) * NSWidth(strip);
}

- (NSTimeInterval)timeForX:(CGFloat)x {
    NSRect strip = [self stripRect];
    return MIN(MAX((x - NSMinX(strip)) / NSWidth(strip), 0.0), 1.0) * self.cuts.duration;
}

- (void)setFrameSize:(NSSize)newSize {
    BOOL widthChanged = fabs(newSize.width - NSWidth(self.frame)) > 0.5;
    [super setFrameSize:newSize];
    [self placePlayhead];
    self.needsDisplay = YES;
    if (widthChanged && _asset != nil) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(generateThumbnails) object:nil];
        [self performSelector:@selector(generateThumbnails) withObject:nil afterDelay:0.25];
    }
}

#pragma mark State

- (void)setCuts:(CSCutList *)cuts {
    _cuts = cuts;
    if (self.selectedPiece >= cuts.count) {
        self.selectedPiece = -1;
    }
    [self placePlayhead];
    self.needsDisplay = YES;
}

- (void)setCurrentTime:(NSTimeInterval)time {
    _currentTime = MIN(MAX(time, 0.0), self.cuts.duration);
    [self placePlayhead];
}

- (void)setSelectedPiece:(NSInteger)index {
    if (_selectedPiece == index) {
        return;
    }
    _selectedPiece = index;
    self.needsDisplay = YES;
    if (self.onSelectionChanged != nil) {
        self.onSelectionChanged();
    }
}

- (void)placePlayhead {
    NSRect strip = [self stripRect];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _playhead.frame = CGRectMake(round([self xForTime:self.currentTime]) - 1.0, NSMinY(strip) - 3.0, 2.0, NSHeight(strip) + 9.0);
    [CATransaction commit];
}

#pragma mark Thumbnails

- (void)loadThumbnailsFromAsset:(AVAsset *)asset {
    _asset = asset;
    [self generateThumbnails];
}

- (void)stopLoading {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(generateThumbnails) object:nil];
    [_generator cancelAllCGImageGeneration];
    _generator = nil;
    _asset = nil;
    [_thumbnails removeAllObjects];
}

- (void)generateThumbnails {
    AVAssetTrack *track = [_asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    NSRect strip = [self stripRect];
    if (track == nil || NSHeight(strip) < 8.0) {
        return;
    }
    [_generator cancelAllCGImageGeneration];
    CGRect box = CGRectApplyAffineTransform((CGRect){CGPointZero, track.naturalSize}, track.preferredTransform);
    CGFloat aspect = box.size.height > 0 ? fabs(box.size.width / box.size.height) : 1.6;
    CGFloat width = MIN(MAX(NSHeight(strip) * aspect, 36.0), 150.0);
    _slots = MAX(1, (NSInteger)ceil(NSWidth(strip) / width));
    _thumbnailWidth = NSWidth(strip) / (CGFloat)_slots;
    [_thumbnails removeAllObjects];

    CGFloat scale = self.window.backingScaleFactor ?: 2.0;
    _generator = [[AVAssetImageGenerator alloc] initWithAsset:_asset];
    _generator.appliesPreferredTrackTransform = YES;
    _generator.maximumSize = CGSizeMake(0, NSHeight(strip) * scale);
    NSTimeInterval step = self.cuts.duration / (NSTimeInterval)_slots;
    _generator.requestedTimeToleranceBefore = CMTimeMakeWithSeconds(step / 2.0, 600);
    _generator.requestedTimeToleranceAfter = CMTimeMakeWithSeconds(step / 2.0, 600);

    NSMutableArray<NSValue *> *times = [NSMutableArray array];
    for (NSInteger i = 0; i < _slots; i++) {
        [times addObject:[NSValue valueWithCMTime:CMTimeMakeWithSeconds(((NSTimeInterval)i + 0.5) * step, 60000)]];
    }
    AVAssetImageGenerator *generator = _generator;
    __weak typeof(self) weakSelf = self;
    [generator generateCGImagesAsynchronouslyForTimes:times completionHandler:^(CMTime requested, CGImageRef image, CMTime actual,
                                                                                AVAssetImageGeneratorResult result, NSError *error) {
        if (result != AVAssetImageGeneratorSucceeded || image == NULL) {
            return;
        }
        id boxed = (__bridge id)image;
        NSInteger slot = (NSInteger)floor(CMTimeGetSeconds(requested) / step);
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil || self->_generator != generator) {
                return;
            }
            self->_thumbnails[@(slot)] = boxed;
            self.needsDisplay = YES;
        });
    }];
}

#pragma mark Mouse

/// The nearest draggable edge, as an index into the pieces, or -1. 0 and `count` are the two ends of the clip.
- (NSInteger)edgeNearPoint:(NSPoint)point {
    if (!NSPointInRect(point, NSInsetRect([self stripRect], -8.0, -4.0))) {
        return -1;
    }
    NSInteger best = -1;
    CGFloat bestDistance = 7.0;
    for (NSInteger i = 0; i <= self.cuts.count; i++) {
        BOOL leftRemoved = i == 0 || [self.cuts isPieceRemoved:i - 1];
        BOOL rightRemoved = i == self.cuts.count || [self.cuts isPieceRemoved:i];
        if (leftRemoved && rightRemoved) {
            continue;
        }
        NSTimeInterval time = i == self.cuts.count ? self.cuts.duration : [self.cuts startOfPiece:i];
        CGFloat distance = fabs([self xForTime:time] - point.x);
        if (distance < bestDistance) {
            best = i;
            bestDistance = distance;
        }
    }
    return best;
}

- (void)updateCursorAtPoint:(NSPoint)point flags:(NSEventModifierFlags)flags {
    if ([self edgeNearPoint:point] >= 0) {
        [[NSCursor resizeLeftRightCursor] set];
    } else if ((flags & NSEventModifierFlagShift) && NSPointInRect(point, [self stripRect])) {
        [[NSCursor crosshairCursor] set];
    } else {
        [[NSCursor arrowCursor] set];
    }
}

- (void)cursorUpdate:(NSEvent *)event { [self mouseMoved:event]; }
- (void)mouseMoved:(NSEvent *)event {
    [self updateCursorAtPoint:[self convertPoint:event.locationInWindow fromView:nil] flags:event.modifierFlags];
}

- (void)seekTo:(NSTimeInterval)time {
    self.currentTime = time;
    if (self.onSeek != nil) {
        self.onSeek(self.currentTime);
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    _downPoint = point;
    _moved = NO;
    _playheadAtDown = self.currentTime;
    _cutsAtDragStart = self.cuts;
    _dragEdge = [self edgeNearPoint:point];
    if (event.modifierFlags & NSEventModifierFlagShift) {
        _drag = CSTimelineDragRange;
        _rangeStart = _rangeEnd = [self timeForX:point.x];
    } else if (_dragEdge >= 0) {
        _drag = CSTimelineDragEdge;
    } else {
        _drag = CSTimelineDragScrub;
        [self seekTo:[self timeForX:point.x]];
    }
    if (self.onScrubbing != nil) {
        self.onScrubbing(YES);
    }
}

- (void)mouseDragged:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (!_moved && fabs(point.x - _downPoint.x) < 2.0) {
        return;
    }
    NSTimeInterval time = [self timeForX:point.x];
    BOOL first = !_moved;
    _moved = YES;

    if (_drag == CSTimelineDragScrub) {
        [self seekTo:time];
    } else if (_drag == CSTimelineDragRange) {
        _rangeEnd = time;
        [self seekTo:time];
        self.needsDisplay = YES;
    } else if (_drag == CSTimelineDragEdge) {
        if (first) {
            if (self.onWillEdit != nil) {
                self.onWillEdit();
            }
            // Pulling in the very start or end creates the removed piece that the drag then resizes.
            CSCutList *cuts = _cutsAtDragStart;
            if (_dragEdge == 0 || _dragEdge == cuts.count) {
                BOOL atStart = _dragEdge == 0;
                NSMutableArray *edges = [cuts.edges mutableCopy];
                NSMutableArray *removed = [cuts.removed mutableCopy];
                [edges insertObject:@(atStart ? 0.0 : cuts.duration) atIndex:atStart ? 1 : edges.count - 1];
                [removed insertObject:@YES atIndex:atStart ? 0 : removed.count];
                _cutsAtDragStart = [CSCutList listWithEdges:edges removed:removed];
                _dragEdge = atStart ? 1 : _dragEdge;
            }
        }
        // Snap to where the playhead was, so a cut can be lined up with the frame that was on screen.
        NSTimeInterval target = fabs([self xForTime:_playheadAtDown] - point.x) < 5.0 ? _playheadAtDown : time;
        self.cuts = [_cutsAtDragStart movingEdge:_dragEdge to:target];
        [self seekTo:_dragEdge < self.cuts.count ? [self.cuts startOfPiece:_dragEdge] : self.cuts.duration];
        if (self.onDidEdit != nil) {
            self.onDidEdit();
        }
    }
}

- (void)mouseUp:(NSEvent *)event {
    CSTimelineDrag drag = _drag;
    _drag = CSTimelineDragNone;
    if (drag == CSTimelineDragRange && _moved) {
        CSCutList *next = [self.cuts removingFrom:MIN(_rangeStart, _rangeEnd) to:MAX(_rangeStart, _rangeEnd)];
        if (next != nil) {
            if (self.onWillEdit != nil) {
                self.onWillEdit();
            }
            self.cuts = next;
            self.selectedPiece = -1;
        }
    } else if (drag == CSTimelineDragEdge && _moved) {
        self.cuts = [self.cuts tidied];
    } else if (!_moved) {
        NSInteger piece = [self.cuts pieceAtTime:[self timeForX:_downPoint.x]];
        self.selectedPiece = (self.cuts.count > 1) ? piece : -1;
    }
    self.needsDisplay = YES;
    if (self.onDidEdit != nil) {
        self.onDidEdit();
    }
    if (self.onScrubbing != nil) {
        self.onScrubbing(NO);
    }
}

#pragma mark Drawing

- (void)drawRulerAboveStrip:(NSRect)strip {
    static const NSTimeInterval steps[] = {0.1, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800, 3600};
    NSTimeInterval step = steps[14];
    for (int i = 0; i < 15; i++) {
        if (steps[i] / self.cuts.duration * NSWidth(strip) >= 64.0) {
            step = steps[i];
            break;
        }
    }
    NSDictionary *attributes = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.0 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [CSTheme mutedText]
    };
    for (NSTimeInterval time = 0.0; time <= self.cuts.duration + 0.001; time += step) {
        NSInteger whole = (NSInteger)floor(time + 0.0001);
        NSString *text = step < 1.0
            ? [NSString stringWithFormat:@"%ld:%05.2f", (long)whole / 60, fmod(time, 60.0)]
            : [NSString stringWithFormat:@"%ld:%02ld", (long)whole / 60, (long)whole % 60];
        CGFloat x = [self xForTime:time];
        if (x + [text sizeWithAttributes:attributes].width > NSMaxX(self.bounds)) {
            break;
        }
        [text drawAtPoint:NSMakePoint(x, NSMaxY(strip) + 5.0) withAttributes:attributes];
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    NSRect strip = [self stripRect];
    NSColor *accent = [CSTheme videoAccent];
    [self drawRulerAboveStrip:strip];

    NSBezierPath *clip = [NSBezierPath bezierPathWithRoundedRect:strip xRadius:CSRadiusSmall yRadius:CSRadiusSmall];
    [NSGraphicsContext saveGraphicsState];
    [clip addClip];
    [[CSTheme pillSurface] setFill];
    NSRectFillUsingOperation(strip, NSCompositingOperationSourceOver);
    CGContextRef context = [NSGraphicsContext currentContext].CGContext;
    for (NSNumber *slot in _thumbnails) {
        CGImageRef image = (__bridge CGImageRef)_thumbnails[slot];
        CGRect cell = CGRectMake(NSMinX(strip) + slot.doubleValue * _thumbnailWidth, NSMinY(strip), _thumbnailWidth, NSHeight(strip));
        CGFloat scale = MAX(cell.size.width / CGImageGetWidth(image), cell.size.height / CGImageGetHeight(image));
        CGSize size = CGSizeMake(CGImageGetWidth(image) * scale, CGImageGetHeight(image) * scale);
        CGContextSaveGState(context);
        CGContextClipToRect(context, cell);
        CGContextDrawImage(context, CGRectMake(CGRectGetMidX(cell) - size.width / 2.0, CGRectGetMidY(cell) - size.height / 2.0,
                                               size.width, size.height), image);
        CGContextRestoreGState(context);
    }

    // Removed pieces fade back into the window, with a line through them.
    for (NSInteger i = 0; i < self.cuts.count; i++) {
        if (![self.cuts isPieceRemoved:i]) {
            continue;
        }
        CGFloat x0 = [self xForTime:[self.cuts startOfPiece:i]];
        CGFloat x1 = [self xForTime:[self.cuts endOfPiece:i]];
        NSRect rect = NSMakeRect(x0, NSMinY(strip), x1 - x0, NSHeight(strip));
        [[[CSTheme surface] colorWithAlphaComponent:0.86] setFill];
        NSRectFillUsingOperation(rect, NSCompositingOperationSourceOver);
        [[CSTheme border] setFill];
        NSRectFillUsingOperation(NSMakeRect(x0 + 6.0, floor(NSMidY(strip)), MAX(0.0, x1 - x0 - 12.0), 1.0), NSCompositingOperationSourceOver);
    }
    if (_drag == CSTimelineDragRange && _moved) {
        CGFloat x0 = [self xForTime:MIN(_rangeStart, _rangeEnd)];
        CGFloat x1 = [self xForTime:MAX(_rangeStart, _rangeEnd)];
        [[[CSTheme danger] colorWithAlphaComponent:0.45] setFill];
        NSRectFillUsingOperation(NSMakeRect(x0, NSMinY(strip), x1 - x0, NSHeight(strip)), NSCompositingOperationSourceOver);
    }
    [NSGraphicsContext restoreGraphicsState];

    for (NSInteger i = 0; i < self.cuts.count; i++) {
        BOOL removed = [self.cuts isPieceRemoved:i];
        BOOL selected = (i == self.selectedPiece);
        if (removed && !selected) {
            continue;
        }
        CGFloat x0 = [self xForTime:[self.cuts startOfPiece:i]];
        CGFloat x1 = [self xForTime:[self.cuts endOfPiece:i]];
        NSRect rect = NSInsetRect(NSMakeRect(x0, NSMinY(strip), x1 - x0, NSHeight(strip)), 1.0, 1.0);
        NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:CSRadiusSmall yRadius:CSRadiusSmall];
        if (selected && !removed) {
            [[accent colorWithAlphaComponent:0.3] setFill];
            NSRectFillUsingOperation(rect, NSCompositingOperationSourceOver);
        }
        outline.lineWidth = selected ? 4.0 : 2.0;
        [(removed ? [CSTheme mutedText] : accent) setStroke];
        [outline stroke];
        if (!removed && NSWidth(rect) > 26.0) {
            for (int side = 0; side < 2; side++) {
                NSRect grip = NSMakeRect(side == 0 ? x0 : x1 - 8.0, NSMinY(strip), 8.0, NSHeight(strip));
                [accent setFill];
                [[NSBezierPath bezierPathWithRoundedRect:grip xRadius:3.0 yRadius:3.0] fill];
                [[CSTheme onVideoAccent] setFill];
                NSRectFill(NSMakeRect(NSMidX(grip) - 0.5, NSMidY(grip) - 6.0, 1.0, 12.0));
            }
        }
    }
}

@end
