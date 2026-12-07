#import <Cocoa/Cocoa.h>
#import <CoreMedia/CoreMedia.h>

NS_ASSUME_NONNULL_BEGIN

/// Represents a moment/section inside the video to be cut out (removed) during playback & export.
@interface CSVideoCutSegment : NSObject <NSCopying>
@property (nonatomic) NSTimeInterval startTime;
@property (nonatomic) NSTimeInterval endTime;
- (instancetype)initWithStartTime:(NSTimeInterval)startTime endTime:(NSTimeInterval)endTime;
@end

/// Interactive timeline scrubber, outer trim range selector, and multi-segment cut editor.
@interface VideoTimelineTrimmerView : NSView

@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) NSTimeInterval currentTime;
@property (nonatomic) NSTimeInterval trimStartTime;
@property (nonatomic) NSTimeInterval trimEndTime;
@property (nonatomic) double nominalFPS;
@property (nonatomic) BOOL isPlaying;

/// Cut-out segments inside [trimStartTime, trimEndTime]
@property (nonatomic, readonly) NSArray<CSVideoCutSegment *> *cutSegments;
@property (nonatomic) NSInteger selectedCutIndex;

/// Callbacks
@property (nonatomic, copy, nullable) void (^onSeek)(NSTimeInterval time);
@property (nonatomic, copy, nullable) void (^onTrimChanged)(NSTimeInterval startTime, NSTimeInterval endTime);
@property (nonatomic, copy, nullable) void (^onCutsChanged)(NSArray<CSVideoCutSegment *> *cutSegments);
@property (nonatomic, copy, nullable) void (^onScrubbingStateChanged)(BOOL isScrubbing);
@property (nonatomic, copy, nullable) void (^onPlayPauseToggle)(void);

- (instancetype)initWithFrame:(NSRect)frame duration:(NSTimeInterval)duration;

/// Set the in-point (trim start) to current playhead time.
- (void)setInPointToCurrentTime;

/// Set the out-point (trim end) to current playhead time.
- (void)setOutPointToCurrentTime;

/// Adds a cut-out section at the current playhead time.
- (void)addCutAtCurrentTime;

/// Programmatically adds a cut-out section [startTime, endTime] (merged/clamped safely).
- (BOOL)addCutFrom:(NSTimeInterval)startTime to:(NSTimeInterval)endTime;

/// Removes the currently selected cut-out section (or the last one if none selected).
- (void)removeSelectedCut;

/// Removes all interior cut-out sections while preserving outer trim points.
- (void)clearCuts;

/// Reset trim and all cuts to full duration (0 to duration).
- (void)resetTrim;

/// Steps playhead by frame interval (e.g. 1.0 / 30.0).
- (void)stepFrames:(NSInteger)frameCount fps:(double)fps;

/// Returns YES if video has outer trim or any interior cut segments.
- (BOOL)isTrimmed;

/// Returns kept time ranges (NSValue wrapping CMTimeRange) in chronological order.
- (NSArray<NSValue *> *)keptTimeRanges;

/// Total kept duration (outer trimmed span minus all cut-out segments).
- (NSTimeInterval)keptDuration;

/// Selected trimmed duration (alias for keptDuration).
- (NSTimeInterval)trimmedDuration;

@end

NS_ASSUME_NONNULL_END
