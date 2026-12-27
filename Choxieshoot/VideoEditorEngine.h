#import <AVFoundation/AVFoundation.h>
#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^CSExportProgress)(float progress);
typedef void (^CSExportCompletion)(BOOL success, NSError * _Nullable error);

/// Everything the user can change about a clip.
@interface CSVideoEdit : NSObject <NSCopying>

/// Source time ranges to keep, in order. Empty means the whole video.
@property (nonatomic, copy) NSArray<NSValue *> *keptRanges;
/// Crop in source pixels, origin at the top-left. CGRectZero means no crop.
@property (nonatomic) CGRect cropRect;
/// Clockwise: 0, 90, 180 or 270.
@property (nonatomic) NSInteger rotation;
/// 0.25 to 4.
@property (nonatomic) CGFloat speed;
/// 0.0 to 1.0 (default 1.0).
@property (nonatomic) CGFloat volume;
@property (nonatomic) BOOL muted;

+ (instancetype)editKeepingFrom:(NSTimeInterval)start to:(NSTimeInterval)end;

@end

/// Renders an edit to MP4, MOV, GIF or a still. The source file is never modified:
/// output goes to a temporary file that replaces the destination only on success,
/// so exporting on top of the source is safe.
@interface VideoEditorEngine : NSObject

/// Size in pixels after the track's own rotation is applied.
+ (CGSize)displaySizeOfAsset:(AVAsset *)asset;

+ (nullable AVAssetExportSession *)exportVideoAtURL:(NSURL *)sourceURL
                                               edit:(CSVideoEdit *)edit
                                      toDestination:(NSURL *)destinationURL
                                           progress:(nullable CSExportProgress)progress
                                         completion:(CSExportCompletion)completion;

/// Returns a block that cancels the export. `maxDimension` limits the longest side in pixels.
+ (nullable void (^)(void))exportGifAtURL:(NSURL *)sourceURL
                                     edit:(CSVideoEdit *)edit
                                      fps:(CGFloat)fps
                             maxDimension:(CGFloat)maxDimension
                            toDestination:(NSURL *)destinationURL
                                 progress:(nullable CSExportProgress)progress
                               completion:(CSExportCompletion)completion;

+ (nullable NSImage *)frameOfVideoAtURL:(NSURL *)sourceURL
                                 atTime:(NSTimeInterval)time
                                   edit:(CSVideoEdit *)edit
                                  error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
