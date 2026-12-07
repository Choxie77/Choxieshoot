#import "VideoTimelineTrimmerView.h"
#import "CSTheme.h"
#import "CSHoverTooltip.h"
#import <AVFoundation/AVFoundation.h>

@implementation CSVideoCutSegment

- (instancetype)initWithStartTime:(NSTimeInterval)startTime endTime:(NSTimeInterval)endTime {
    if ((self = [super init])) {
        _startTime = startTime;
        _endTime = endTime;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] allocWithZone:zone] initWithStartTime:self.startTime endTime:self.endTime];
}

@end

typedef NS_ENUM(NSInteger, CSTrimDragTarget) {
    CSTrimDragNone = 0,
    CSTrimDragInHandle,
    CSTrimDragOutHandle,
    CSTrimDragPlayhead,
    CSTrimDragCutLeftHandle,
    CSTrimDragCutRightHandle,
    CSTrimDragCutBody,
    CSTrimDragNewCut
};

@interface VideoTimelineTrimmerView ()

@property (nonatomic) CSTrimDragTarget activeDrag;
@property (nonatomic) NSPoint dragStartPoint;
@property (nonatomic) NSTimeInterval dragStartTime;
@property (nonatomic) NSTimeInterval dragInitialStartTime;
@property (nonatomic) NSTimeInterval dragInitialEndTime;
@property (nonatomic) NSInteger dragCutIndex;
@property (nonatomic) BOOL hasPreviewNewCut;
@property (nonatomic) NSTimeInterval previewNewCutStart;
@property (nonatomic) NSTimeInterval previewNewCutEnd;

@property (nonatomic, strong) NSMutableArray<CSVideoCutSegment *> *mutableCuts;
@property (nonatomic, strong, nullable) NSTrackingArea *trackingArea;

@property (nonatomic, strong) NSButton *playPauseButton;
@property (nonatomic, strong) NSButton *inButton;
@property (nonatomic, strong) NSButton *outButton;
@property (nonatomic, strong) NSButton *cutButton;
@property (nonatomic, strong) NSButton *restoreCutButton;
@property (nonatomic, strong) NSButton *prevFrameButton;
@property (nonatomic, strong) NSButton *nextFrameButton;
@property (nonatomic, strong) NSButton *resetButton;

@end

@implementation VideoTimelineTrimmerView

- (instancetype)initWithFrame:(NSRect)frame duration:(NSTimeInterval)duration {
    self = [super initWithFrame:frame];
    if (self) {
        _duration = MAX(0.1, duration);
        _currentTime = 0.0;
        _trimStartTime = 0.0;
        _trimEndTime = _duration;
        _activeDrag = CSTrimDragNone;
        _isPlaying = NO;
        _mutableCuts = [NSMutableArray array];
        _selectedCutIndex = NSNotFound;
        _dragCutIndex = NSNotFound;
        self.wantsLayer = YES;

        [self setupButtons];
        [self layoutButtons];
        [self updateCutButtonsState];
    }
    return self;
}

- (NSArray<CSVideoCutSegment *> *)cutSegments {
    return [self.mutableCuts copy];
}

- (void)setupButtons {
    self.playPauseButton = [self createButtonWithSymbol:@"play.fill"
                                                  title:@""
                                                tooltip:@"Play / Pause (Space)"
                                                 action:@selector(playPauseClicked:)];
    self.playPauseButton.bezelColor = [CSTheme accent];
    [self addSubview:self.playPauseButton];

    self.inButton = [self createButtonWithSymbol:nil
                                           title:@"[ In"
                                         tooltip:@"Set In-Point / Cut Start ([ or I)"
                                          action:@selector(inClicked:)];
    [self addSubview:self.inButton];

    self.outButton = [self createButtonWithSymbol:nil
                                            title:@"Out ]"
                                          tooltip:@"Set Out-Point / Cut End (] or O)"
                                           action:@selector(outClicked:)];
    [self addSubview:self.outButton];

    self.cutButton = [self createButtonWithSymbol:@"scissors"
                                            title:@"Cut"
                                          tooltip:@"Cut out a moment at playhead (X) — or Shift+drag on timeline"
                                           action:@selector(cutClicked:)];
    self.cutButton.bezelColor = [CSTheme danger];
    [self addSubview:self.cutButton];

    self.restoreCutButton = [self createButtonWithSymbol:@"trash"
                                                   title:@""
                                                 tooltip:@"Remove selected cut section (Delete)"
                                                  action:@selector(restoreCutClicked:)];
    [self addSubview:self.restoreCutButton];

    self.prevFrameButton = [self createButtonWithSymbol:@"chevron.backward"
                                                  title:@""
                                                tooltip:@"Step Back 1 Frame (←)"
                                                 action:@selector(prevFrameClicked:)];
    [self addSubview:self.prevFrameButton];

    self.nextFrameButton = [self createButtonWithSymbol:@"chevron.forward"
                                                  title:@""
                                                tooltip:@"Step Forward 1 Frame (→)"
                                                 action:@selector(nextFrameClicked:)];
    [self addSubview:self.nextFrameButton];

    self.resetButton = [self createButtonWithSymbol:@"arrow.counterclockwise"
                                              title:@""
                                            tooltip:@"Reset Trim & All Cuts"
                                             action:@selector(resetClicked:)];
    [self addSubview:self.resetButton];

    CSHoverTooltipManager *tips = [CSHoverTooltipManager sharedManager];
    [tips registerView:self.playPauseButton
                 title:@"Play / Pause"
              shortcut:@"Space"
           explanation:@"Play or pause video preview. Playback automatically skips over red cut sections."];
    [tips registerView:self.inButton
                 title:@"Set Start (In)"
              shortcut:@"[ / I"
           explanation:@"Trim away everything before the current playhead position."];
    [tips registerView:self.outButton
                 title:@"Set End (Out)"
              shortcut:@"] / O"
           explanation:@"Trim away everything after the current playhead position."];
    [tips registerView:self.cutButton
                 title:@"Cut Out Moment"
              shortcut:@"X"
           explanation:@"Insert a red cut-out section at the playhead (or Shift + drag on the timeline) to remove specific moments inside the video."];
    [tips registerView:self.restoreCutButton
                 title:@"Remove Selected Cut"
              shortcut:@"Delete"
           explanation:@"Restore the currently selected red cut-out section back into the kept video."];
    [tips registerView:self.prevFrameButton
                 title:@"Previous Frame"
              shortcut:@"←"
           explanation:@"Step the playhead backward by one frame for precise cut placement."];
    [tips registerView:self.nextFrameButton
                 title:@"Next Frame"
              shortcut:@"→"
           explanation:@"Step the playhead forward by one frame for precise cut placement."];
    [tips registerView:self.resetButton
                 title:@"Reset Trim & Cuts"
              shortcut:nil
           explanation:@"Restore the full video duration and remove all interior cut-out sections."];
}

- (NSButton *)createButtonWithSymbol:(nullable NSString *)symbol
                               title:(NSString *)title
                             tooltip:(NSString *)tooltip
                              action:(SEL)action {
    NSButton *btn = [NSButton buttonWithTitle:title target:self action:action];
    btn.bezelStyle = NSBezelStyleInline;
    btn.font = [NSFont monospacedDigitSystemFontOfSize:11.0 weight:NSFontWeightSemibold];
    if (symbol != nil) {
        NSImage *img = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tooltip];
        if (img != nil) {
            btn.image = img;
            btn.imagePosition = title.length > 0 ? NSImageLeading : NSImageOnly;
        }
    }
    btn.toolTip = tooltip;
    [btn setAccessibilityLabel:tooltip];
    return btn;
}

- (void)updateCutButtonsState {
    self.restoreCutButton.enabled = (self.mutableCuts.count > 0);
}

- (void)playPauseClicked:(id)sender {
    if (self.onPlayPauseToggle) {
        self.onPlayPauseToggle();
    }
}

- (void)inClicked:(id)sender {
    [self setInPointToCurrentTime];
}

- (void)outClicked:(id)sender {
    [self setOutPointToCurrentTime];
}

- (void)cutClicked:(id)sender {
    [self addCutAtCurrentTime];
}

- (void)restoreCutClicked:(id)sender {
    [self removeSelectedCut];
}

- (void)prevFrameClicked:(id)sender {
    [self stepFrames:-1 fps:30.0];
}

- (void)nextFrameClicked:(id)sender {
    [self stepFrames:1 fps:30.0];
}

- (void)resetClicked:(id)sender {
    [self resetTrim];
}

- (void)setIsPlaying:(BOOL)isPlaying {
    _isPlaying = isPlaying;
    NSString *sym = isPlaying ? @"pause.fill" : @"play.fill";
    NSImage *img = [NSImage imageWithSystemSymbolName:sym accessibilityDescription:@"Play/Pause"];
    self.playPauseButton.image = img;
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [super resizeSubviewsWithOldSize:oldSize];
    [self layoutButtons];
}

- (void)layoutButtons {
    CGFloat totalW = NSWidth(self.bounds);
    if (totalW <= 0) { return; }

    CGFloat btnY = 6.0;
    CGFloat btnH = 26.0;

    // Left buttons
    self.playPauseButton.frame = NSMakeRect(8.0, btnY, 30.0, btnH);
    self.inButton.frame = NSMakeRect(42.0, btnY, 40.0, btnH);
    self.outButton.frame = NSMakeRect(86.0, btnY, 44.0, btnH);
    self.cutButton.frame = NSMakeRect(134.0, btnY, 54.0, btnH);
    self.restoreCutButton.frame = NSMakeRect(192.0, btnY, 26.0, btnH);

    // Right buttons
    CGFloat rightX = totalW - 8.0;
    self.resetButton.frame = NSMakeRect(rightX - 26.0, btnY, 26.0, btnH);
    rightX -= (26.0 + 4.0);

    self.nextFrameButton.frame = NSMakeRect(rightX - 26.0, btnY, 26.0, btnH);
    rightX -= (26.0 + 4.0);

    self.prevFrameButton.frame = NSMakeRect(rightX - 26.0, btnY, 26.0, btnH);
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.trackingArea != nil) {
        [self removeTrackingArea:self.trackingArea];
    }
    NSTrackingAreaOptions options = NSTrackingActiveInKeyWindow |
                                    NSTrackingMouseMoved |
                                    NSTrackingCursorUpdate |
                                    NSTrackingInVisibleRect;
    self.trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                     options:options
                                                       owner:self
                                                    userInfo:nil];
    [self addTrackingArea:self.trackingArea];
}

- (void)setDuration:(NSTimeInterval)duration {
    _duration = MAX(0.1, duration);
    if (_trimEndTime > _duration || _trimEndTime <= 0.0) {
        _trimEndTime = _duration;
    }
    if (_trimStartTime >= _trimEndTime) {
        _trimStartTime = 0.0;
    }
    _currentTime = MIN(MAX(_currentTime, 0.0), _duration);
    [self sanitizeCutsAndNotify:NO];
    self.needsDisplay = YES;
}

- (void)setCurrentTime:(NSTimeInterval)currentTime {
    _currentTime = MIN(MAX(currentTime, 0.0), _duration);
    self.needsDisplay = YES;
}

- (void)setTrimStartTime:(NSTimeInterval)trimStartTime {
    _trimStartTime = MIN(MAX(trimStartTime, 0.0), _trimEndTime - 0.05);
    [self sanitizeCutsAndNotify:YES];
    self.needsDisplay = YES;
}

- (void)setTrimEndTime:(NSTimeInterval)trimEndTime {
    _trimEndTime = MAX(MIN(trimEndTime, _duration), _trimStartTime + 0.05);
    [self sanitizeCutsAndNotify:YES];
    self.needsDisplay = YES;
}

- (BOOL)isTrimmed {
    return (_trimStartTime > 0.05 || (_duration - _trimEndTime) > 0.05 || self.mutableCuts.count > 0);
}

- (NSTimeInterval)keptDuration {
    NSTimeInterval span = MAX(0.0, _trimEndTime - _trimStartTime);
    NSTimeInterval removed = 0.0;
    for (CSVideoCutSegment *seg in self.mutableCuts) {
        removed += MAX(0.0, seg.endTime - seg.startTime);
    }
    return MAX(0.0, span - removed);
}

- (NSTimeInterval)trimmedDuration {
    return [self keptDuration];
}

- (NSArray<NSValue *> *)keptTimeRanges {
    NSTimeInterval s0 = MAX(0.0, _trimStartTime);
    NSTimeInterval s1 = MAX(s0 + 0.05, MIN(_duration, _trimEndTime));
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];

    NSTimeInterval cursor = s0;
    for (CSVideoCutSegment *cut in self.mutableCuts) {
        NSTimeInterval cStart = MAX(s0, MIN(s1, cut.startTime));
        NSTimeInterval cEnd = MAX(cStart, MIN(s1, cut.endTime));
        if (cStart - cursor >= 0.05) {
            CMTimeRange r = CMTimeRangeMake(CMTimeMakeWithSeconds(cursor, 600),
                                            CMTimeMakeWithSeconds(cStart - cursor, 600));
            [ranges addObject:[NSValue valueWithCMTimeRange:r]];
        }
        if (cEnd > cursor) {
            cursor = cEnd;
        }
    }
    if (s1 - cursor >= 0.05) {
        CMTimeRange r = CMTimeRangeMake(CMTimeMakeWithSeconds(cursor, 600),
                                        CMTimeMakeWithSeconds(s1 - cursor, 600));
        [ranges addObject:[NSValue valueWithCMTimeRange:r]];
    }
    if (ranges.count == 0) {
        CMTimeRange fallback = CMTimeRangeMake(CMTimeMakeWithSeconds(s0, 600),
                                               CMTimeMakeWithSeconds(s1 - s0, 600));
        [ranges addObject:[NSValue valueWithCMTimeRange:fallback]];
    }
    return ranges;
}

- (void)sanitizeCutsAndNotify:(BOOL)notify {
    if (self.mutableCuts.count == 0) {
        self.selectedCutIndex = NSNotFound;
        [self updateCutButtonsState];
        return;
    }
    NSMutableArray<CSVideoCutSegment *> *valid = [NSMutableArray array];
    for (CSVideoCutSegment *seg in self.mutableCuts) {
        NSTimeInterval s = MAX(_trimStartTime, MIN(_trimEndTime, seg.startTime));
        NSTimeInterval e = MAX(_trimStartTime, MIN(_trimEndTime, seg.endTime));
        if (e - s >= 0.08) {
            [valid addObject:[[CSVideoCutSegment alloc] initWithStartTime:s endTime:e]];
        }
    }
    [valid sortUsingComparator:^NSComparisonResult(CSVideoCutSegment *a, CSVideoCutSegment *b) {
        if (a.startTime < b.startTime) return NSOrderedAscending;
        if (a.startTime > b.startTime) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    // Merge overlapping or nearly touching cuts
    NSMutableArray<CSVideoCutSegment *> *merged = [NSMutableArray array];
    for (CSVideoCutSegment *seg in valid) {
        CSVideoCutSegment *last = merged.lastObject;
        if (last != nil && seg.startTime <= last.endTime + 0.02) {
            last.endTime = MAX(last.endTime, seg.endTime);
        } else {
            [merged addObject:seg];
        }
    }

    self.mutableCuts = merged;
    if (self.selectedCutIndex != NSNotFound &&
        (self.selectedCutIndex < 0 || self.selectedCutIndex >= (NSInteger)self.mutableCuts.count)) {
        self.selectedCutIndex = self.mutableCuts.count > 0 ? (NSInteger)self.mutableCuts.count - 1 : NSNotFound;
    }
    [self updateCutButtonsState];
    if (notify && self.onCutsChanged) {
        self.onCutsChanged([self.mutableCuts copy]);
    }
}

- (void)addCutAtCurrentTime {
    NSTimeInterval activeSpan = _trimEndTime - _trimStartTime;
    if (activeSpan < 0.25) {
        return;
    }
    NSTimeInterval defaultLen = MIN(MAX(self.duration * 0.12, 0.35), MIN(2.0, activeSpan * 0.35));
    NSTimeInterval candidateStart = MIN(MAX(self.currentTime, _trimStartTime + 0.05), _trimEndTime - 0.15);

    // If playhead is already inside an existing cut, shift start right after it
    for (CSVideoCutSegment *seg in self.mutableCuts) {
        if (candidateStart >= seg.startTime - 0.02 && candidateStart < seg.endTime) {
            candidateStart = MIN(seg.endTime + 0.05, _trimEndTime - 0.15);
        }
    }
    NSTimeInterval candidateEnd = MIN(_trimEndTime - 0.05, candidateStart + defaultLen);
    if (candidateEnd - candidateStart < 0.10) {
        // Fallback: try placing right before trimEndTime or in the largest kept range
        NSArray<NSValue *> *kept = [self keptTimeRanges];
        CMTimeRange best = kCMTimeRangeZero;
        Float64 bestDur = 0.0;
        for (NSValue *v in kept) {
            CMTimeRange r = v.CMTimeRangeValue;
            Float64 d = CMTimeGetSeconds(r.duration);
            if (d > bestDur) {
                bestDur = d;
                best = r;
            }
        }
        if (bestDur < 0.20) {
            return;
        }
        Float64 bs = CMTimeGetSeconds(best.start);
        candidateStart = bs + bestDur * 0.25;
        candidateEnd = MIN(bs + bestDur * 0.75, candidateStart + defaultLen);
    }
    [self addCutFrom:candidateStart to:candidateEnd];
}

- (BOOL)addCutFrom:(NSTimeInterval)startTime to:(NSTimeInterval)endTime {
    NSTimeInterval s = MAX(_trimStartTime, MIN(_trimEndTime, MIN(startTime, endTime)));
    NSTimeInterval e = MAX(_trimStartTime, MIN(_trimEndTime, MAX(startTime, endTime)));
    if (e - s < 0.08) {
        return NO;
    }

    // Check that adding this cut still leaves >= 0.08s of kept video
    NSMutableArray<CSVideoCutSegment *> *backup = [[NSMutableArray alloc] initWithArray:self.mutableCuts copyItems:YES];
    [self.mutableCuts addObject:[[CSVideoCutSegment alloc] initWithStartTime:s endTime:e]];
    [self sanitizeCutsAndNotify:NO];
    if ([self keptDuration] < 0.08) {
        self.mutableCuts = backup;
        [self updateCutButtonsState];
        return NO;
    }

    // Select the segment containing (s + e) * 0.5
    NSTimeInterval mid = (s + e) * 0.5;
    self.selectedCutIndex = NSNotFound;
    for (NSInteger i = 0; i < (NSInteger)self.mutableCuts.count; i++) {
        CSVideoCutSegment *seg = self.mutableCuts[i];
        if (mid >= seg.startTime - 0.01 && mid <= seg.endTime + 0.01) {
            self.selectedCutIndex = i;
            break;
        }
    }
    if (self.selectedCutIndex == NSNotFound && self.mutableCuts.count > 0) {
        self.selectedCutIndex = (NSInteger)self.mutableCuts.count - 1;
    }

    [self updateCutButtonsState];
    if (self.onCutsChanged) {
        self.onCutsChanged([self.mutableCuts copy]);
    }
    self.needsDisplay = YES;
    return YES;
}

- (void)removeSelectedCut {
    if (self.mutableCuts.count == 0) {
        return;
    }
    NSInteger idx = self.selectedCutIndex;
    if (idx == NSNotFound || idx < 0 || idx >= (NSInteger)self.mutableCuts.count) {
        idx = (NSInteger)self.mutableCuts.count - 1;
    }
    [self.mutableCuts removeObjectAtIndex:(NSUInteger)idx];
    if (self.mutableCuts.count == 0) {
        self.selectedCutIndex = NSNotFound;
    } else {
        self.selectedCutIndex = MIN(idx, (NSInteger)self.mutableCuts.count - 1);
    }
    [self updateCutButtonsState];
    if (self.onCutsChanged) {
        self.onCutsChanged([self.mutableCuts copy]);
    }
    self.needsDisplay = YES;
}

- (void)clearCuts {
    if (self.mutableCuts.count == 0) {
        return;
    }
    [self.mutableCuts removeAllObjects];
    self.selectedCutIndex = NSNotFound;
    [self updateCutButtonsState];
    if (self.onCutsChanged) {
        self.onCutsChanged(@[]);
    }
    self.needsDisplay = YES;
}

- (void)setInPointToCurrentTime {
    NSTimeInterval newIn = MIN(_currentTime, _trimEndTime - 0.05);
    self.trimStartTime = MAX(0.0, newIn);
    if (self.onTrimChanged) {
        self.onTrimChanged(self.trimStartTime, self.trimEndTime);
    }
    self.needsDisplay = YES;
}

- (void)setOutPointToCurrentTime {
    NSTimeInterval newOut = MAX(_currentTime, _trimStartTime + 0.05);
    self.trimEndTime = MIN(self.duration, newOut);
    if (self.onTrimChanged) {
        self.onTrimChanged(self.trimStartTime, self.trimEndTime);
    }
    self.needsDisplay = YES;
}

- (void)resetTrim {
    _trimStartTime = 0.0;
    _trimEndTime = self.duration;
    [self.mutableCuts removeAllObjects];
    self.selectedCutIndex = NSNotFound;
    [self updateCutButtonsState];
    if (self.onTrimChanged) {
        self.onTrimChanged(self.trimStartTime, self.trimEndTime);
    }
    if (self.onCutsChanged) {
        self.onCutsChanged(@[]);
    }
    self.needsDisplay = YES;
}

- (void)stepFrames:(NSInteger)frameCount fps:(double)fps {
    double safeFps = fps > 1.0 ? fps : 30.0;
    NSTimeInterval delta = (double)frameCount / safeFps;
    NSTimeInterval newTime = MIN(MAX(self.currentTime + delta, 0.0), self.duration);
    self.currentTime = newTime;
    if (self.onSeek) {
        self.onSeek(newTime);
    }
    self.needsDisplay = YES;
}

#pragma mark - Geometry Helpers

- (NSRect)trackRect {
    CGFloat leftMargin = 226.0;
    CGFloat rightMargin = 102.0;
    CGFloat trackH = 26.0;
    CGFloat padBottom = 6.0;
    CGFloat totalW = NSWidth(self.bounds);
    CGFloat trackW = MAX(60.0, totalW - leftMargin - rightMargin);
    return NSMakeRect(leftMargin, padBottom, trackW, trackH);
}

- (CGFloat)xForTime:(NSTimeInterval)time {
    NSRect track = [self trackRect];
    if (self.duration <= 0.0) {
        return track.origin.x;
    }
    CGFloat fraction = time / self.duration;
    return track.origin.x + fraction * track.size.width;
}

- (NSTimeInterval)timeForX:(CGFloat)x {
    NSRect track = [self trackRect];
    if (track.size.width <= 0) {
        return 0.0;
    }
    CGFloat fraction = (x - track.origin.x) / track.size.width;
    fraction = MIN(MAX(fraction, 0.0), 1.0);
    return fraction * self.duration;
}

- (NSRect)inHandleRect {
    NSRect track = [self trackRect];
    CGFloat x = [self xForTime:self.trimStartTime];
    return NSMakeRect(floor(x - 7.0), track.origin.y - 2.0, 14.0, track.size.height + 4.0);
}

- (NSRect)outHandleRect {
    NSRect track = [self trackRect];
    CGFloat x = [self xForTime:self.trimEndTime];
    return NSMakeRect(floor(x - 7.0), track.origin.y - 2.0, 14.0, track.size.height + 4.0);
}

- (NSRect)playheadRect {
    NSRect track = [self trackRect];
    CGFloat x = [self xForTime:self.currentTime];
    return NSMakeRect(floor(x - 6.0), track.origin.y - 4.0, 12.0, track.size.height + 8.0);
}

#pragma mark - Hit Testing

- (CSTrimDragTarget)targetAtPoint:(NSPoint)point modifiers:(NSEventModifierFlags)flags cutIndexOut:(NSInteger *)cutIndexOut {
    if (cutIndexOut != NULL) {
        *cutIndexOut = NSNotFound;
    }
    if (NSPointInRect(point, [self inHandleRect])) {
        return CSTrimDragInHandle;
    }
    if (NSPointInRect(point, [self outHandleRect])) {
        return CSTrimDragOutHandle;
    }

    NSRect track = [self trackRect];
    if (point.y >= track.origin.y - 4.0 && point.y <= NSMaxY(track) + 4.0) {
        // Check cut edge handles first
        for (NSInteger i = 0; i < (NSInteger)self.mutableCuts.count; i++) {
            CSVideoCutSegment *seg = self.mutableCuts[i];
            CGFloat x0 = [self xForTime:seg.startTime];
            CGFloat x1 = [self xForTime:seg.endTime];
            if (fabs(point.x - x0) <= 5.5) {
                if (cutIndexOut) *cutIndexOut = i;
                return CSTrimDragCutLeftHandle;
            }
            if (fabs(point.x - x1) <= 5.5) {
                if (cutIndexOut) *cutIndexOut = i;
                return CSTrimDragCutRightHandle;
            }
        }
    }

    if (NSPointInRect(point, [self playheadRect])) {
        return CSTrimDragPlayhead;
    }

    if (NSPointInRect(point, track)) {
        for (NSInteger i = 0; i < (NSInteger)self.mutableCuts.count; i++) {
            CSVideoCutSegment *seg = self.mutableCuts[i];
            CGFloat x0 = [self xForTime:seg.startTime];
            CGFloat x1 = [self xForTime:seg.endTime];
            if (point.x > x0 + 5.5 && point.x < x1 - 5.5) {
                if (cutIndexOut) *cutIndexOut = i;
                return CSTrimDragCutBody;
            }
        }
        if ((flags & NSEventModifierFlagShift) != 0) {
            return CSTrimDragNewCut;
        }
        return CSTrimDragPlayhead;
    }
    return CSTrimDragNone;
}

- (void)cursorUpdate:(NSEvent *)event {
    NSPoint loc = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger cutIdx = NSNotFound;
    CSTrimDragTarget target = [self targetAtPoint:loc modifiers:event.modifierFlags cutIndexOut:&cutIdx];
    if (target == CSTrimDragInHandle || target == CSTrimDragOutHandle ||
        target == CSTrimDragCutLeftHandle || target == CSTrimDragCutRightHandle) {
        [[NSCursor resizeLeftRightCursor] set];
    } else if (target == CSTrimDragCutBody) {
        [[NSCursor openHandCursor] set];
    } else if (target == CSTrimDragNewCut) {
        [[NSCursor crosshairCursor] set];
    } else {
        [[NSCursor arrowCursor] set];
    }
}

- (void)mouseMoved:(NSEvent *)event {
    [self cursorUpdate:event];
}

#pragma mark - Mouse Events

- (void)rightMouseDown:(NSEvent *)event {
    NSPoint loc = [self convertPoint:event.locationInWindow fromView:nil];
    NSRect track = [self trackRect];
    if (NSPointInRect(loc, track)) {
        NSTimeInterval t = [self timeForX:loc.x];
        NSInteger hitCut = NSNotFound;
        for (NSInteger i = 0; i < (NSInteger)self.mutableCuts.count; i++) {
            CSVideoCutSegment *seg = self.mutableCuts[i];
            if (t >= seg.startTime && t <= seg.endTime) {
                hitCut = i;
                break;
            }
        }
        if (hitCut != NSNotFound) {
            self.selectedCutIndex = hitCut;
            self.needsDisplay = YES;
            NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Cut"];
            NSMenuItem *delItem = [[NSMenuItem alloc] initWithTitle:@"Remove This Cut"
                                                             action:@selector(removeSelectedCut)
                                                      keyEquivalent:@""];
            delItem.target = self;
            [menu addItem:delItem];
            if (self.mutableCuts.count > 1) {
                NSMenuItem *clearItem = [[NSMenuItem alloc] initWithTitle:@"Clear All Cuts"
                                                                   action:@selector(clearCuts)
                                                            keyEquivalent:@""];
                clearItem.target = self;
                [menu addItem:clearItem];
            }
            [NSMenu popUpContextMenu:menu withEvent:event forView:self];
            return;
        }
    }
    [super rightMouseDown:event];
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint loc = [self convertPoint:event.locationInWindow fromView:nil];
    self.dragStartPoint = loc;
    self.dragStartTime = [self timeForX:loc.x];
    self.dragInitialStartTime = self.trimStartTime;
    self.dragInitialEndTime = self.trimEndTime;

    NSInteger cutIdx = NSNotFound;
    self.activeDrag = [self targetAtPoint:loc modifiers:event.modifierFlags cutIndexOut:&cutIdx];
    self.dragCutIndex = cutIdx;

    if (cutIdx != NSNotFound && cutIdx >= 0 && cutIdx < (NSInteger)self.mutableCuts.count) {
        self.selectedCutIndex = cutIdx;
        self.dragInitialStartTime = self.mutableCuts[cutIdx].startTime;
        self.dragInitialEndTime = self.mutableCuts[cutIdx].endTime;
    } else if (self.activeDrag == CSTrimDragPlayhead) {
        NSTimeInterval t = [self timeForX:loc.x];
        self.currentTime = t;
        if (self.onSeek) {
            self.onSeek(t);
        }
    } else if (self.activeDrag == CSTrimDragNewCut) {
        self.hasPreviewNewCut = YES;
        self.previewNewCutStart = self.dragStartTime;
        self.previewNewCutEnd = self.dragStartTime;
    }

    if (self.onScrubbingStateChanged && self.activeDrag != CSTrimDragNone && self.activeDrag != CSTrimDragNewCut) {
        self.onScrubbingStateChanged(YES);
    }
    self.needsDisplay = YES;
}

- (void)mouseDragged:(NSEvent *)event {
    if (self.activeDrag == CSTrimDragNone) {
        return;
    }
    NSPoint loc = [self convertPoint:event.locationInWindow fromView:nil];
    NSTimeInterval t = [self timeForX:loc.x];

    switch (self.activeDrag) {
        case CSTrimDragInHandle: {
            self.trimStartTime = MIN(MAX(t, 0.0), self.trimEndTime - 0.05);
            self.currentTime = self.trimStartTime;
            if (self.onSeek) {
                self.onSeek(self.trimStartTime);
            }
            if (self.onTrimChanged) {
                self.onTrimChanged(self.trimStartTime, self.trimEndTime);
            }
            break;
        }
        case CSTrimDragOutHandle: {
            self.trimEndTime = MAX(MIN(t, self.duration), self.trimStartTime + 0.05);
            self.currentTime = self.trimEndTime;
            if (self.onSeek) {
                self.onSeek(self.trimEndTime);
            }
            if (self.onTrimChanged) {
                self.onTrimChanged(self.trimStartTime, self.trimEndTime);
            }
            break;
        }
        case CSTrimDragPlayhead: {
            self.currentTime = t;
            if (self.onSeek) {
                self.onSeek(t);
            }
            break;
        }
        case CSTrimDragCutLeftHandle: {
            if (self.dragCutIndex >= 0 && self.dragCutIndex < (NSInteger)self.mutableCuts.count) {
                CSVideoCutSegment *seg = self.mutableCuts[self.dragCutIndex];
                NSTimeInterval minBound = self.trimStartTime;
                if (self.dragCutIndex > 0) {
                    minBound = MAX(minBound, self.mutableCuts[self.dragCutIndex - 1].endTime + 0.05);
                }
                NSTimeInterval nextStart = MIN(MAX(t, minBound), seg.endTime - 0.08);
                seg.startTime = nextStart;
                self.currentTime = nextStart;
                if (self.onSeek) {
                    self.onSeek(nextStart);
                }
                if (self.onCutsChanged) {
                    self.onCutsChanged([self.mutableCuts copy]);
                }
            }
            break;
        }
        case CSTrimDragCutRightHandle: {
            if (self.dragCutIndex >= 0 && self.dragCutIndex < (NSInteger)self.mutableCuts.count) {
                CSVideoCutSegment *seg = self.mutableCuts[self.dragCutIndex];
                NSTimeInterval maxBound = self.trimEndTime;
                if (self.dragCutIndex + 1 < (NSInteger)self.mutableCuts.count) {
                    maxBound = MIN(maxBound, self.mutableCuts[self.dragCutIndex + 1].startTime - 0.05);
                }
                NSTimeInterval nextEnd = MAX(MIN(t, maxBound), seg.startTime + 0.08);
                seg.endTime = nextEnd;
                self.currentTime = nextEnd;
                if (self.onSeek) {
                    self.onSeek(nextEnd);
                }
                if (self.onCutsChanged) {
                    self.onCutsChanged([self.mutableCuts copy]);
                }
            }
            break;
        }
        case CSTrimDragCutBody: {
            if (self.dragCutIndex >= 0 && self.dragCutIndex < (NSInteger)self.mutableCuts.count) {
                CSVideoCutSegment *seg = self.mutableCuts[self.dragCutIndex];
                NSTimeInterval deltaT = t - self.dragStartTime;
                NSTimeInterval span = self.dragInitialEndTime - self.dragInitialStartTime;
                NSTimeInterval minBound = self.trimStartTime;
                if (self.dragCutIndex > 0) {
                    minBound = MAX(minBound, self.mutableCuts[self.dragCutIndex - 1].endTime + 0.05);
                }
                NSTimeInterval maxBound = self.trimEndTime;
                if (self.dragCutIndex + 1 < (NSInteger)self.mutableCuts.count) {
                    maxBound = MIN(maxBound, self.mutableCuts[self.dragCutIndex + 1].startTime - 0.05);
                }
                NSTimeInterval newStart = MIN(MAX(self.dragInitialStartTime + deltaT, minBound), maxBound - span);
                seg.startTime = newStart;
                seg.endTime = newStart + span;
                if (self.onCutsChanged) {
                    self.onCutsChanged([self.mutableCuts copy]);
                }
            }
            break;
        }
        case CSTrimDragNewCut: {
            NSTimeInterval clampedT = MIN(MAX(t, self.trimStartTime), self.trimEndTime);
            NSTimeInterval clampedStart = MIN(MAX(self.dragStartTime, self.trimStartTime), self.trimEndTime);
            self.previewNewCutStart = MIN(clampedStart, clampedT);
            self.previewNewCutEnd = MAX(clampedStart, clampedT);
            break;
        }
        default:
            break;
    }
    self.needsDisplay = YES;
}

- (void)mouseUp:(NSEvent *)event {
    CSTrimDragTarget finishedDrag = self.activeDrag;
    self.activeDrag = CSTrimDragNone;
    self.dragCutIndex = NSNotFound;

    if (finishedDrag == CSTrimDragNewCut && self.hasPreviewNewCut) {
        NSTimeInterval s = self.previewNewCutStart;
        NSTimeInterval e = self.previewNewCutEnd;
        self.hasPreviewNewCut = NO;
        if (e - s >= 0.08) {
            [self addCutFrom:s to:e];
        }
    } else if (finishedDrag != CSTrimDragNone && self.onScrubbingStateChanged) {
        self.onScrubbingStateChanged(NO);
    }
    self.needsDisplay = YES;
}

#pragma mark - Formatting Helpers

- (NSString *)stringForSeconds:(NSTimeInterval)seconds {
    if (seconds < 0) { seconds = 0; }
    NSInteger totalHundredths = (NSInteger)llround(seconds * 100.0);
    NSInteger mins = totalHundredths / 6000;
    NSInteger secs = (totalHundredths % 6000) / 100;
    NSInteger hundredths = totalHundredths % 100;
    return [NSString stringWithFormat:@"%02ld:%02ld.%02ld", (long)mins, (long)secs, (long)hundredths];
}

#pragma mark - Drawing

- (void)drawCutOverlayRect:(NSRect)cutRect selected:(BOOL)selected inTrack:(NSRect)track {
    if (NSWidth(cutRect) < 2.0) {
        return;
    }
    NSColor *danger = [CSTheme danger];
    [[danger colorWithAlphaComponent:(selected ? 0.44 : 0.34)] setFill];
    NSRectFillUsingOperation(cutRect, NSCompositingOperationSourceOver);

    // Diagonal hatch stripes inside cut segment
    [NSGraphicsContext saveGraphicsState];
    [[NSBezierPath bezierPathWithRect:cutRect] addClip];
    NSBezierPath *hatch = [NSBezierPath bezierPath];
    CGFloat h = NSHeight(cutRect);
    for (CGFloat hx = NSMinX(cutRect) - h; hx < NSMaxX(cutRect) + h; hx += 8.0) {
        [hatch moveToPoint:NSMakePoint(hx, NSMinY(cutRect))];
        [hatch lineToPoint:NSMakePoint(hx + h, NSMaxY(cutRect))];
    }
    hatch.lineWidth = 1.2;
    [[[NSColor whiteColor] colorWithAlphaComponent:0.25] setStroke];
    [hatch stroke];
    [NSGraphicsContext restoreGraphicsState];

    // Cut border & edge grips
    NSBezierPath *border = [NSBezierPath bezierPathWithRect:cutRect];
    border.lineWidth = selected ? 1.8 : 1.2;
    [(selected ? [NSColor whiteColor] : danger) setStroke];
    [border stroke];

    CGFloat gripW = 4.0;
    NSRect leftGrip = NSMakeRect(NSMinX(cutRect), NSMinY(track), MIN(gripW, NSWidth(cutRect) * 0.4), NSHeight(track));
    NSRect rightGrip = NSMakeRect(NSMaxX(cutRect) - MIN(gripW, NSWidth(cutRect) * 0.4), NSMinY(track), MIN(gripW, NSWidth(cutRect) * 0.4), NSHeight(track));
    [danger setFill];
    NSRectFill(leftGrip);
    NSRectFill(rightGrip);
}

- (void)drawRect:(NSRect)dirtyRect {
    [self layoutButtons];
    NSRect track = [self trackRect];

    // 1. Text Labels Header (Time Readouts)
    CGFloat labelY = NSMaxY(track) + 5.0;
    NSDictionary *labelAttr = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [CSTheme mutedText]
    };
    NSDictionary *boldAttr = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [CSTheme text]
    };
    NSDictionary *accentAttr = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [CSTheme accent]
    };

    // Left label: In point
    NSString *inStr = [NSString stringWithFormat:@"In %@", [self stringForSeconds:self.trimStartTime]];
    [inStr drawAtPoint:NSMakePoint(track.origin.x, labelY) withAttributes:labelAttr];

    // Center label: Playhead & cut info
    NSTimeInterval kept = [self keptDuration];
    NSTimeInterval cutDuration = self.duration - kept;
    NSString *centerStr;
    if (self.mutableCuts.count > 0) {
        centerStr = [NSString stringWithFormat:@"✂ Kept %@ (%lu %@ · -%.1fs)",
                     [self stringForSeconds:kept],
                     (unsigned long)self.mutableCuts.count,
                     self.mutableCuts.count == 1 ? @"cut" : @"cuts",
                     cutDuration];
    } else if (cutDuration > 0.05) {
        centerStr = [NSString stringWithFormat:@"✂ %@ (cut %.1fs)",
                     [self stringForSeconds:kept], cutDuration];
    } else {
        centerStr = [NSString stringWithFormat:@"▶ %@", [self stringForSeconds:self.currentTime]];
    }
    NSSize centerSize = [centerStr sizeWithAttributes:accentAttr];
    CGFloat centerX = floor(NSMidX(track) - centerSize.width / 2.0);
    [centerStr drawAtPoint:NSMakePoint(centerX, labelY) withAttributes:(cutDuration > 0.05 ? accentAttr : boldAttr)];

    // Right label: Out point / total
    NSString *outStr = [NSString stringWithFormat:@"Out %@ / %@",
                        [self stringForSeconds:self.trimEndTime],
                        [self stringForSeconds:self.duration]];
    NSSize outSize = [outStr sizeWithAttributes:labelAttr];
    CGFloat outLabelX = NSMaxX(track) - outSize.width;
    [outStr drawAtPoint:NSMakePoint(outLabelX, labelY) withAttributes:labelAttr];

    // 2. Track Background
    NSBezierPath *trackPath = [NSBezierPath bezierPathWithRoundedRect:track xRadius:4.0 yRadius:4.0];
    [[[NSColor blackColor] colorWithAlphaComponent:0.6] setFill];
    [trackPath fill];
    [[CSTheme subtleBorder] setStroke];
    trackPath.lineWidth = 1.0;
    [trackPath stroke];

    // 3. Tick Marks along track
    NSInteger tickCount = 20;
    NSBezierPath *ticks = [NSBezierPath bezierPath];
    ticks.lineWidth = 1.0;
    for (NSInteger i = 1; i < tickCount; i++) {
        CGFloat tx = track.origin.x + (track.size.width / (CGFloat)tickCount) * i;
        CGFloat th = (i % 5 == 0) ? 5.0 : 2.5;
        [ticks moveToPoint:NSMakePoint(tx, track.origin.y + 2.0)];
        [ticks lineToPoint:NSMakePoint(tx, track.origin.y + 2.0 + th)];
    }
    [[NSColor colorWithWhite:1.0 alpha:0.12] setStroke];
    [ticks stroke];

    // 4. Highlighted Active Trim Range
    CGFloat inX = [self xForTime:self.trimStartTime];
    CGFloat outX = [self xForTime:self.trimEndTime];
    CGFloat rangeW = MAX(2.0, outX - inX);
    NSRect activeRect = NSMakeRect(inX, track.origin.y, rangeW, track.size.height);

    NSBezierPath *activeFill = [NSBezierPath bezierPathWithRect:activeRect];
    [[[CSTheme accent] colorWithAlphaComponent:0.25] setFill];
    [activeFill fill];

    // 4b. Cut-out segments inside active range
    for (NSInteger i = 0; i < (NSInteger)self.mutableCuts.count; i++) {
        CSVideoCutSegment *seg = self.mutableCuts[i];
        CGFloat cx0 = [self xForTime:seg.startTime];
        CGFloat cx1 = [self xForTime:seg.endTime];
        NSRect cutRect = NSMakeRect(cx0, track.origin.y, MAX(2.0, cx1 - cx0), track.size.height);
        [self drawCutOverlayRect:cutRect selected:(i == self.selectedCutIndex) inTrack:track];
    }
    if (self.hasPreviewNewCut) {
        CGFloat px0 = [self xForTime:self.previewNewCutStart];
        CGFloat px1 = [self xForTime:self.previewNewCutEnd];
        NSRect pRect = NSMakeRect(px0, track.origin.y, MAX(2.0, px1 - px0), track.size.height);
        [self drawCutOverlayRect:pRect selected:YES inTrack:track];
    }

    // Top and bottom borders on active range
    NSBezierPath *activeBorders = [NSBezierPath bezierPath];
    [activeBorders moveToPoint:NSMakePoint(inX, track.origin.y)];
    [activeBorders lineToPoint:NSMakePoint(outX, track.origin.y)];
    [activeBorders moveToPoint:NSMakePoint(inX, NSMaxY(track))];
    [activeBorders lineToPoint:NSMakePoint(outX, NSMaxY(track))];
    [[CSTheme accent] setStroke];
    activeBorders.lineWidth = 1.5;
    [activeBorders stroke];

    // Dimmed excluded areas outside active range
    if (inX > track.origin.x) {
        NSRect leftDim = NSMakeRect(track.origin.x, track.origin.y, inX - track.origin.x, track.size.height);
        NSBezierPath *ld = [NSBezierPath bezierPathWithRect:leftDim];
        [[NSColor colorWithCalibratedWhite:0.0 alpha:0.45] setFill];
        [ld fill];
    }
    if (outX < NSMaxX(track)) {
        NSRect rightDim = NSMakeRect(outX, track.origin.y, NSMaxX(track) - outX, track.size.height);
        NSBezierPath *rd = [NSBezierPath bezierPathWithRect:rightDim];
        [[NSColor colorWithCalibratedWhite:0.0 alpha:0.45] setFill];
        [rd fill];
    }

    // 5. In-Point Handle (Left)
    NSRect inR = [self inHandleRect];
    NSBezierPath *inHandle = [NSBezierPath bezierPathWithRoundedRect:inR xRadius:3.5 yRadius:3.5];
    [[CSTheme accent] setFill];
    [inHandle fill];
    [[NSColor whiteColor] setStroke];
    inHandle.lineWidth = 1.0;
    [inHandle stroke];

    NSDictionary *gripAttr = @{
        NSFontAttributeName: [NSFont systemFontOfSize:10.0 weight:NSFontWeightBlack],
        NSForegroundColorAttributeName: [NSColor whiteColor]
    };
    NSString *inIcon = @"[";
    NSSize inIconSize = [inIcon sizeWithAttributes:gripAttr];
    [inIcon drawAtPoint:NSMakePoint(floor(NSMidX(inR) - inIconSize.width / 2.0),
                                    floor(NSMidY(inR) - inIconSize.height / 2.0))
         withAttributes:gripAttr];

    // 6. Out-Point Handle (Right)
    NSRect outR = [self outHandleRect];
    NSBezierPath *outHandle = [NSBezierPath bezierPathWithRoundedRect:outR xRadius:3.5 yRadius:3.5];
    [[CSTheme accent] setFill];
    [outHandle fill];
    [[NSColor whiteColor] setStroke];
    outHandle.lineWidth = 1.0;
    [outHandle stroke];

    NSString *outIcon = @"]";
    NSSize outIconSize = [outIcon sizeWithAttributes:gripAttr];
    [outIcon drawAtPoint:NSMakePoint(floor(NSMidX(outR) - outIconSize.width / 2.0),
                                     floor(NSMidY(outR) - outIconSize.height / 2.0))
          withAttributes:gripAttr];

    // 7. Playhead Needle
    CGFloat phX = [self xForTime:self.currentTime];
    NSBezierPath *needle = [NSBezierPath bezierPath];
    needle.lineWidth = 1.5;
    [needle moveToPoint:NSMakePoint(phX, track.origin.y - 1.0)];
    [needle lineToPoint:NSMakePoint(phX, track.origin.y + track.size.height + 3.0)];
    [[NSColor whiteColor] setStroke];
    [needle stroke];

    // Playhead top marker
    NSBezierPath *phHead = [NSBezierPath bezierPath];
    CGFloat headY = track.origin.y + track.size.height + 3.0;
    [phHead moveToPoint:NSMakePoint(phX - 4.5, headY + 4.5)];
    [phHead lineToPoint:NSMakePoint(phX + 4.5, headY + 4.5)];
    [phHead lineToPoint:NSMakePoint(phX, headY)];
    [phHead closePath];
    [[NSColor whiteColor] setFill];
    [phHead fill];
}

@end
