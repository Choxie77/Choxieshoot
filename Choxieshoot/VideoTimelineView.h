#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Where the clip is split and which pieces are removed. Immutable, so undo is just keeping the old one.
@interface CSCutList : NSObject

+ (instancetype)wholeClipOfDuration:(NSTimeInterval)duration;

@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) NSInteger count;
- (NSTimeInterval)startOfPiece:(NSInteger)index;
- (NSTimeInterval)endOfPiece:(NSInteger)index;
- (BOOL)isPieceRemoved:(NSInteger)index;
- (NSInteger)pieceAtTime:(NSTimeInterval)time;

@property (nonatomic, readonly) BOOL isEdited;             ///< Something is removed
@property (nonatomic, readonly) NSTimeInterval keptDuration;
@property (nonatomic, readonly) NSArray<NSValue *> *keptRanges;

/// The same time if it is kept, else the start of the next kept piece, else NAN at the end.
- (NSTimeInterval)nextKeptTimeFrom:(NSTimeInterval)time;
@property (nonatomic, readonly) NSTimeInterval firstKeptTime;

// Each returns a new list, or nil when the edit would do nothing or leave no video.
- (nullable CSCutList *)splitAt:(NSTimeInterval)time;
- (nullable CSCutList *)settingPiece:(NSInteger)index removed:(BOOL)removed;
- (nullable CSCutList *)removingFrom:(NSTimeInterval)start to:(NSTimeInterval)end;
/// Moves the edge at the start of `index` (1..<count). Edges cannot cross.
- (CSCutList *)movingEdge:(NSInteger)index to:(NSTimeInterval)time;
/// Drops slivers and joins neighbouring removed pieces.
- (CSCutList *)tidied;

@end

/// Filmstrip timeline. Click to move the playhead and pick a piece, drag a piece's edge to trim it,
/// Shift-drag across the strip to remove that part.
@interface VideoTimelineView : NSView

@property (nonatomic, strong) CSCutList *cuts;
@property (nonatomic) NSTimeInterval currentTime;
/// The picked piece, or -1.
@property (nonatomic) NSInteger selectedPiece;

@property (nonatomic, copy, nullable) void (^onSeek)(NSTimeInterval time);
@property (nonatomic, copy, nullable) void (^onScrubbing)(BOOL active);
/// Called before `cuts` changes because of the mouse, with the value to restore on undo.
@property (nonatomic, copy, nullable) void (^onWillEdit)(void);
@property (nonatomic, copy, nullable) void (^onDidEdit)(void);
@property (nonatomic, copy, nullable) void (^onSelectionChanged)(void);

- (void)loadThumbnailsFromAsset:(AVAsset *)asset;
- (void)stopLoading;

@end

NS_ASSUME_NONNULL_END
