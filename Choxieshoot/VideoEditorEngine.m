#import "VideoEditorEngine.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <stdatomic.h>

static const CMTimeScale kScale = 60000;

static NSError *EditorError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.choxieshoot.videoeditor"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static void OnMain(dispatch_block_t block) {
    dispatch_async(dispatch_get_main_queue(), block);
}

@implementation CSVideoEdit

- (instancetype)init {
    if ((self = [super init])) {
        _keptRanges = @[];
        _speed = 1.0;
        _volume = 1.0;
    }
    return self;
}

+ (instancetype)editKeepingFrom:(NSTimeInterval)start to:(NSTimeInterval)end {
    CSVideoEdit *edit = [[self alloc] init];
    CMTimeRange range = CMTimeRangeFromTimeToTime(CMTimeMakeWithSeconds(start, kScale), CMTimeMakeWithSeconds(end, kScale));
    edit.keptRanges = @[[NSValue valueWithCMTimeRange:range]];
    return edit;
}

- (id)copyWithZone:(NSZone *)zone {
    CSVideoEdit *copy = [[CSVideoEdit alloc] init];
    copy.keptRanges = self.keptRanges;
    copy.cropRect = self.cropRect;
    copy.rotation = self.rotation;
    copy.speed = self.speed;
    copy.volume = self.volume;
    copy.muted = self.muted;
    return copy;
}

@end

/// An edit applied to an asset, ready to render.
@interface CSRenderPlan : NSObject
@property (nonatomic, strong) AVMutableComposition *composition;
@property (nonatomic, strong, nullable) AVMutableVideoComposition *videoComposition;
@property (nonatomic, strong, nullable) AVMutableAudioMix *audioMix;
@property (nonatomic) CMTime duration;
@property (nonatomic) BOOL isUntouched;
@end

@implementation CSRenderPlan
@end

@implementation VideoEditorEngine

+ (CGSize)displaySizeOfAsset:(AVAsset *)asset {
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    CGRect box = CGRectApplyAffineTransform((CGRect){CGPointZero, track.naturalSize}, track.preferredTransform);
    return CGSizeMake(round(box.size.width), round(box.size.height));
}

/// Clamps to the source, snaps to even pixels, and returns the full frame when there is nothing to crop.
+ (CGRect)resolvedCrop:(CGRect)crop inSize:(CGSize)size {
    CGRect full = CGRectMake(0, 0, floor(size.width / 2.0) * 2.0, floor(size.height / 2.0) * 2.0);
    if (crop.size.width < 2.0 || crop.size.height < 2.0) {
        return full;
    }
    CGFloat width = MIN(MAX(floor(crop.size.width / 2.0) * 2.0, 32.0), full.size.width);
    CGFloat height = MIN(MAX(floor(crop.size.height / 2.0) * 2.0, 32.0), full.size.height);
    CGFloat x = MIN(MAX(floor(crop.origin.x / 2.0) * 2.0, 0.0), full.size.width - width);
    CGFloat y = MIN(MAX(floor(crop.origin.y / 2.0) * 2.0, 0.0), full.size.height - height);
    return CGRectMake(x, y, width, height);
}

+ (NSInteger)normalizedRotation:(NSInteger)degrees {
    return ((degrees % 360) + 360) % 360;
}

+ (NSArray<NSValue *> *)resolvedRanges:(NSArray<NSValue *> *)ranges inRange:(CMTimeRange)whole {
    NSMutableArray<NSValue *> *result = [NSMutableArray array];
    for (NSValue *value in ranges) {
        CMTimeRange range = CMTimeRangeGetIntersection(value.CMTimeRangeValue, whole);
        if (CMTIMERANGE_IS_VALID(range) && CMTimeGetSeconds(range.duration) >= 0.02) {
            [result addObject:[NSValue valueWithCMTimeRange:range]];
        }
    }
    return result.count > 0 ? result : @[[NSValue valueWithCMTimeRange:whole]];
}

+ (nullable CSRenderPlan *)planForAsset:(AVAsset *)asset
                                   edit:(CSVideoEdit *)edit
                           maxDimension:(CGFloat)maxDimension
                                    fps:(CGFloat)fps
                                  error:(NSError **)error {
    AVAssetTrack *source = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (source == nil) {
        *error = EditorError(422, @"This file has no video in it.");
        return nil;
    }

    CMTimeRange whole = source.timeRange;
    NSArray<NSValue *> *ranges = [self resolvedRanges:edit.keptRanges inRange:whole];
    CGSize size = [self displaySizeOfAsset:asset];
    CGRect crop = [self resolvedCrop:edit.cropRect inSize:size];
    NSInteger rotation = [self normalizedRotation:edit.rotation];
    CGFloat speed = (edit.speed >= 0.25 && edit.speed <= 4.0) ? edit.speed : 1.0;

    BOOL cutsNothing = ranges.count == 1 &&
        fabs(CMTimeGetSeconds(ranges.firstObject.CMTimeRangeValue.duration) - CMTimeGetSeconds(whole.duration)) < 0.02;
    BOOL cropsNothing = fabs(crop.size.width - size.width) < 1.0 && fabs(crop.size.height - size.height) < 1.0;

    CSRenderPlan *plan = [[CSRenderPlan alloc] init];
    NSArray<AVAssetTrack *> *audio = edit.muted ? @[] : [asset tracksWithMediaType:AVMediaTypeAudio];
    BOOL dropsAudio = edit.muted && [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
    CGFloat volume = MIN(MAX(edit.volume, 0.0), 2.0);
    BOOL volumeChanged = !edit.muted && audio.count > 0 && fabs(volume - 1.0) >= 0.01;
    // Two audio tracks (system + microphone) must be mixed, since most players only play the first.
    plan.isUntouched = cutsNothing && cropsNothing && rotation == 0 && fabs(speed - 1.0) < 0.01 && !dropsAudio && !volumeChanged && audio.count < 2;

    plan.composition = [AVMutableComposition composition];
    AVMutableCompositionTrack *video = [plan.composition addMutableTrackWithMediaType:AVMediaTypeVideo
                                                                     preferredTrackID:kCMPersistentTrackID_Invalid];
    CMTime cursor = kCMTimeZero;
    for (NSValue *value in ranges) {
        CMTimeRange range = value.CMTimeRangeValue;
        if (![video insertTimeRange:range ofTrack:source atTime:cursor error:error]) {
            return nil;
        }
        cursor = CMTimeAdd(cursor, range.duration);
    }
    NSMutableArray<AVMutableAudioMixInputParameters *> *mixParams = [NSMutableArray array];
    for (AVAssetTrack *track in audio) {
        AVMutableCompositionTrack *target = [plan.composition addMutableTrackWithMediaType:AVMediaTypeAudio
                                                                          preferredTrackID:kCMPersistentTrackID_Invalid];
        CMTime position = kCMTimeZero;
        for (NSValue *value in ranges) {
            CMTimeRange range = value.CMTimeRangeValue;
            CMTimeRange available = CMTimeRangeGetIntersection(range, track.timeRange);
            if (CMTIMERANGE_IS_VALID(available) && CMTimeGetSeconds(available.duration) > 0.01) {
                // Audio can start after the picture does, so keep its offset inside the range.
                CMTime offset = CMTimeSubtract(available.start, range.start);
                [target insertTimeRange:available ofTrack:track atTime:CMTimeAdd(position, offset) error:nil];
            }
            position = CMTimeAdd(position, range.duration);
        }
        if (volumeChanged && target != nil) {
            // AVMutableAudioMixInputParameters clamps volume to [0.0, 1.0].
            // For 100-200% boost, layer a second synchronized track carrying the extra gain.
            float primaryGain = (float)MIN(1.0, volume);
            AVMutableAudioMixInputParameters *param = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:target];
            [param setVolume:primaryGain atTime:kCMTimeZero];
            [mixParams addObject:param];

            if (volume > 1.01) {
                AVMutableCompositionTrack *boostTarget = [plan.composition addMutableTrackWithMediaType:AVMediaTypeAudio
                                                                                       preferredTrackID:kCMPersistentTrackID_Invalid];
                if (boostTarget != nil) {
                    CMTime boostPos = kCMTimeZero;
                    for (NSValue *value in ranges) {
                        CMTimeRange range = value.CMTimeRangeValue;
                        CMTimeRange available = CMTimeRangeGetIntersection(range, track.timeRange);
                        if (CMTIMERANGE_IS_VALID(available) && CMTimeGetSeconds(available.duration) > 0.01) {
                            CMTime offset = CMTimeSubtract(available.start, range.start);
                            [boostTarget insertTimeRange:available ofTrack:track atTime:CMTimeAdd(boostPos, offset) error:nil];
                        }
                        boostPos = CMTimeAdd(boostPos, range.duration);
                    }
                    AVMutableAudioMixInputParameters *boostParam = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:boostTarget];
                    [boostParam setVolume:(float)MIN(1.0, volume - 1.0) atTime:kCMTimeZero];
                    [mixParams addObject:boostParam];
                }
            }
        }
    }
    if (mixParams.count > 0) {
        AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
        mix.inputParameters = mixParams;
        plan.audioMix = mix;
    }

    plan.duration = cursor;
    if (fabs(speed - 1.0) >= 0.01) {
        plan.duration = CMTimeMakeWithSeconds(CMTimeGetSeconds(cursor) / speed, kScale);
        [plan.composition scaleTimeRange:CMTimeRangeMake(kCMTimeZero, cursor) toDuration:plan.duration];
    }

    BOOL needsRender = !cropsNothing || rotation != 0 || maxDimension > 0.0 || fps > 0.0 ||
        fabs(size.width - crop.size.width) >= 1.0 || fabs(size.height - crop.size.height) >= 1.0;
    if (!needsRender) {
        video.preferredTransform = source.preferredTransform;
        return plan;
    }

    // Render space has its origin at the top-left with y pointing down, same as `crop`,
    // so a positive angle turns the picture clockwise.
    CGRect box = CGRectApplyAffineTransform((CGRect){CGPointZero, source.naturalSize}, source.preferredTransform);
    CGAffineTransform transform = CGAffineTransformConcat(source.preferredTransform,
        CGAffineTransformMakeTranslation(-box.origin.x - crop.origin.x, -box.origin.y - crop.origin.y));
    CGSize output = crop.size;
    if (rotation == 90) {
        transform = CGAffineTransformConcat(transform, CGAffineTransformMake(0, 1, -1, 0, crop.size.height, 0));
        output = CGSizeMake(crop.size.height, crop.size.width);
    } else if (rotation == 180) {
        transform = CGAffineTransformConcat(transform, CGAffineTransformMake(-1, 0, 0, -1, crop.size.width, crop.size.height));
    } else if (rotation == 270) {
        transform = CGAffineTransformConcat(transform, CGAffineTransformMake(0, -1, 1, 0, 0, crop.size.width));
        output = CGSizeMake(crop.size.height, crop.size.width);
    }
    CGFloat longest = MAX(output.width, output.height);
    if (maxDimension > 0.0 && longest > maxDimension) {
        CGFloat scale = maxDimension / longest;
        transform = CGAffineTransformConcat(transform, CGAffineTransformMakeScale(scale, scale));
        output = CGSizeMake(output.width * scale, output.height * scale);
    }
    output = CGSizeMake(MAX(2.0, floor(output.width / 2.0) * 2.0), MAX(2.0, floor(output.height / 2.0) * 2.0));

    AVMutableVideoCompositionLayerInstruction *layer =
        [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:video];
    [layer setTransform:transform atTime:kCMTimeZero];
    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, plan.composition.duration);
    instruction.layerInstructions = @[layer];

    CGFloat frameRate = fps > 0.0 ? fps : MIN(60.0, MAX(24.0, source.nominalFrameRate));
    AVMutableVideoComposition *videoComposition = [AVMutableVideoComposition videoComposition];
    videoComposition.frameDuration = CMTimeMakeWithSeconds(1.0 / frameRate, kScale);
    videoComposition.renderSize = output;
    videoComposition.instructions = @[instruction];
    plan.videoComposition = videoComposition;
    return plan;
}

/// Temporary file in system temp dir (avoids hidden dotfiles in iCloud/Desktop/external drives).
+ (nullable NSURL *)stagingURLFor:(NSURL *)destination error:(NSError **)error {
    NSURL *folder = destination.URLByDeletingLastPathComponent;
    if (![[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }
    NSString *ext = destination.pathExtension.length > 0 ? destination.pathExtension : @"mp4";
    NSString *name = [NSString stringWithFormat:@"Choxieshoot-Export-%@.%@", NSUUID.UUID.UUIDString, ext];
    return [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:name];
}

+ (BOOL)moveStaged:(NSURL *)staged to:(NSURL *)destination error:(NSError **)error {
    NSFileManager *files = [NSFileManager defaultManager];
    NSURL *folder = destination.URLByDeletingLastPathComponent;
    [files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    if ([files fileExistsAtPath:destination.path]) {
        if ([files replaceItemAtURL:destination withItemAtURL:staged backupItemName:nil
                            options:NSFileManagerItemReplacementUsingNewMetadataOnly resultingItemURL:nil error:nil]) {
            return YES;
        }
    } else if ([files moveItemAtURL:staged toURL:destination error:nil]) {
        return YES;
    }
    // Cross-volume fallback (e.g. APFS /tmp -> external drive).
    NSError *copyError = nil;
    [files removeItemAtURL:destination error:nil];
    if ([files copyItemAtURL:staged toURL:destination error:&copyError]) {
        [files removeItemAtURL:staged error:nil];
        return YES;
    }
    if (error != NULL) {
        *error = copyError;
    }
    return NO;
}

+ (nullable AVAssetExportSession *)exportVideoAtURL:(NSURL *)sourceURL
                                               edit:(CSVideoEdit *)edit
                                      toDestination:(NSURL *)destinationURL
                                           progress:(nullable CSExportProgress)progress
                                         completion:(CSExportCompletion)completion {
    NSFileManager *files = [NSFileManager defaultManager];
    if (![files fileExistsAtPath:sourceURL.path]) {
        OnMain(^{ completion(NO, EditorError(404, @"The recording can no longer be found on disk.")); });
        return nil;
    }

    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:sourceURL options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
    NSError *error = nil;
    CSRenderPlan *plan = [self planForAsset:asset edit:edit maxDimension:0 fps:0 error:&error];
    NSURL *staged = plan != nil ? [self stagingURLFor:destinationURL error:&error] : nil;
    if (staged == nil) {
        OnMain(^{ completion(NO, error); });
        return nil;
    }

    // Nothing was edited: copy the file as it is, with no quality loss.
    if (plan.isUntouched && [sourceURL.pathExtension.lowercaseString isEqualToString:destinationURL.pathExtension.lowercaseString]) {
        if ([sourceURL.URLByStandardizingPath isEqual:destinationURL.URLByStandardizingPath]) {
            OnMain(^{ completion(YES, nil); });
            return nil;
        }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSError *copyError = nil;
            BOOL ok = [files copyItemAtURL:sourceURL toURL:staged error:&copyError] &&
                      [self moveStaged:staged to:destinationURL error:&copyError];
            if (!ok) {
                [files removeItemAtURL:staged error:nil];
            }
            OnMain(^{ completion(ok, copyError); });
        });
        return nil;
    }

    AVFileType desiredType = [destinationURL.pathExtension.lowercaseString isEqualToString:@"mov"]
        ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
    NSArray<NSString *> *presets = @[AVAssetExportPresetHighestQuality, AVAssetExportPreset1920x1080, AVAssetExportPresetMediumQuality];
    AVAssetExportSession *session = nil;
    for (NSString *preset in presets) {
        AVAssetExportSession *candidate = [[AVAssetExportSession alloc] initWithAsset:plan.composition presetName:preset];
        if (candidate != nil && [candidate.supportedFileTypes containsObject:desiredType]) {
            session = candidate;
            break;
        }
    }
    if (session == nil) {
        session = [[AVAssetExportSession alloc] initWithAsset:plan.composition presetName:AVAssetExportPresetHighestQuality];
    }
    if (session == nil) {
        OnMain(^{ completion(NO, EditorError(500, @"macOS could not start the export.")); });
        return nil;
    }
    session.videoComposition = plan.videoComposition;
    session.audioMix = plan.audioMix;
    session.outputURL = staged;
    session.outputFileType = [session.supportedFileTypes containsObject:desiredType] ? desiredType : (session.supportedFileTypes.firstObject ?: desiredType);
    session.shouldOptimizeForNetworkUse = YES;

    // Give up only when progress has stopped, never because a long video takes a while.
    __block float lastProgress = -1.0f;
    __block NSInteger stalledTicks = 0;
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / 10, NSEC_PER_SEC / 20);
    __weak AVAssetExportSession *weakSession = session;
    dispatch_source_set_event_handler(timer, ^{
        AVAssetExportSession *current = weakSession;
        if (current == nil) {
            return;
        }
        if (progress != nil) {
            progress(current.progress);
        }
        stalledTicks = (current.progress > lastProgress) ? 0 : stalledTicks + 1;
        lastProgress = MAX(lastProgress, current.progress);
        if (stalledTicks > 900) {
            [current cancelExport];
        }
    });
    dispatch_resume(timer);

    [session exportAsynchronouslyWithCompletionHandler:^{
        AVAssetExportSessionStatus status = weakSession.status;
        NSError *exportError = weakSession.error;
        dispatch_source_cancel(timer);
        NSError *moveError = nil;
        BOOL ok = status == AVAssetExportSessionStatusCompleted &&
                  [self moveStaged:staged to:destinationURL error:&moveError];
        if (!ok) {
            [files removeItemAtURL:staged error:nil];
        }
        NSError *result = nil;
        if (!ok) {
            result = status == AVAssetExportSessionStatusCancelled
                ? EditorError(NSUserCancelledError, @"Export cancelled.")
                : (moveError ?: exportError ?: EditorError(500, @"The export failed."));
        }
        OnMain(^{
            if (ok && progress != nil) {
                progress(1.0f);
            }
            completion(ok, result);
        });
    }];
    return session;
}

+ (nullable void (^)(void))exportGifAtURL:(NSURL *)sourceURL
                                     edit:(CSVideoEdit *)edit
                                      fps:(CGFloat)fps
                             maxDimension:(CGFloat)maxDimension
                            toDestination:(NSURL *)destinationURL
                                 progress:(nullable CSExportProgress)progress
                               completion:(CSExportCompletion)completion {
    __block atomic_bool cancelled = false;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:sourceURL options:nil];
        CGFloat rate = MIN(MAX(fps, 5.0), 30.0);
        CSRenderPlan *plan = [self planForAsset:asset edit:edit maxDimension:maxDimension fps:rate error:&error];
        NSURL *staged = plan != nil ? [self stagingURLFor:destinationURL error:&error] : nil;
        if (staged == nil) {
            OnMain(^{ completion(NO, error); });
            return;
        }

        Float64 seconds = CMTimeGetSeconds(plan.duration);
        NSInteger frameCount = MIN(1200, MAX(2, (NSInteger)round(seconds * rate)));
        Float64 step = seconds / (Float64)frameCount;

        AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:plan.composition];
        generator.videoComposition = plan.videoComposition;
        generator.requestedTimeToleranceBefore = CMTimeMakeWithSeconds(step / 2.0, kScale);
        generator.requestedTimeToleranceAfter = CMTimeMakeWithSeconds(step / 2.0, kScale);

        CGImageDestinationRef gif = CGImageDestinationCreateWithURL((__bridge CFURLRef)staged,
                                                                    (__bridge CFStringRef)UTTypeGIF.identifier,
                                                                    (size_t)frameCount, NULL);
        if (gif == NULL) {
            OnMain(^{ completion(NO, EditorError(500, @"Could not create the GIF file.")); });
            return;
        }
        CGImageDestinationSetProperties(gif, (__bridge CFDictionaryRef)@{
            (id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFLoopCount: @0}
        });

        NSInteger written = 0;
        for (NSInteger i = 0; i < frameCount && !atomic_load(&cancelled); i++) {
            @autoreleasepool {
                CGImageRef frame = [generator copyCGImageAtTime:CMTimeMakeWithSeconds((Float64)i * step, kScale)
                                                     actualTime:NULL error:&error];
                if (frame != NULL) {
                    // GIF delays are whole hundredths of a second. Round the running total, not each frame, so
                    // the clip keeps its real length.
                    Float64 delay = (round((i + 1) * step * 100.0) - round(i * step * 100.0)) / 100.0;
                    CGImageDestinationAddImage(gif, frame, (__bridge CFDictionaryRef)@{
                        (id)kCGImagePropertyGIFDictionary: @{
                            (id)kCGImagePropertyGIFDelayTime: @(delay),
                            (id)kCGImagePropertyGIFUnclampedDelayTime: @(delay)
                        }
                    });
                    CGImageRelease(frame);
                    written++;
                }
            }
            if (progress != nil) {
                float fraction = (float)(i + 1) / (float)frameCount;
                OnMain(^{ progress(fraction * 0.95f); });
            }
        }

        BOOL stopped = atomic_load(&cancelled);
        BOOL ok = !stopped && written > 0 && CGImageDestinationFinalize(gif);
        CFRelease(gif);
        ok = ok && [self moveStaged:staged to:destinationURL error:&error];
        if (!ok) {
            [[NSFileManager defaultManager] removeItemAtURL:staged error:nil];
        }
        NSError *result = ok ? nil : (stopped ? EditorError(NSUserCancelledError, @"Export cancelled.")
                                              : (error ?: EditorError(500, @"Could not write the GIF.")));
        OnMain(^{ completion(ok, result); });
    });
    return ^{ atomic_store(&cancelled, true); };
}

+ (nullable NSImage *)frameOfVideoAtURL:(NSURL *)sourceURL
                                 atTime:(NSTimeInterval)time
                                   edit:(CSVideoEdit *)edit
                                  error:(NSError * _Nullable * _Nullable)error {
    NSError *localError = nil;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:sourceURL options:nil];
    CSVideoEdit *still = [edit copy];
    still.keptRanges = @[];
    still.speed = 1.0;
    still.muted = YES;
    // A frame rate forces the render path, so stills go through the same crop and rotation as exports.
    CSRenderPlan *plan = [self planForAsset:asset edit:still maxDimension:0 fps:60 error:&localError];
    CGImageRef frame = NULL;
    if (plan != nil) {
        AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:plan.composition];
        generator.videoComposition = plan.videoComposition;
        generator.requestedTimeToleranceBefore = kCMTimeZero;
        generator.requestedTimeToleranceAfter = CMTimeMake(1, 30);
        NSTimeInterval last = MAX(0.0, CMTimeGetSeconds(plan.duration) - 0.02);
        frame = [generator copyCGImageAtTime:CMTimeMakeWithSeconds(MIN(MAX(time, 0.0), last), kScale)
                                  actualTime:NULL error:&localError];
    }
    if (frame == NULL) {
        if (error != NULL) {
            *error = localError;
        }
        return nil;
    }
    NSImage *image = [[NSImage alloc] initWithCGImage:frame size:NSMakeSize(CGImageGetWidth(frame), CGImageGetHeight(frame))];
    CGImageRelease(frame);
    return image;
}

@end
