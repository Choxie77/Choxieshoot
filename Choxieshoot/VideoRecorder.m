#import "VideoRecorder.h"
#import "ChoxieshootPreferences.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

/// AppKit rectangle (bottom-left origin) to global display coordinates (top-left origin).
static CGRect CGRectForScreenRect(NSRect rect) {
    CGFloat primaryHeight = NSHeight([NSScreen screens].firstObject.frame);
    return CGRectMake(NSMinX(rect), primaryHeight - NSMaxY(rect), NSWidth(rect), NSHeight(rect));
}

static NSError *RecorderError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.choxieshoot.videorecorder" code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static CGPathRef CreateMacCursorPath(CGFloat size) {
    CGMutablePathRef path = CGPathCreateMutable();
    CGFloat s = size / 22.0;
    CGPathMoveToPoint(path, NULL, 0, 0);
    CGPathAddLineToPoint(path, NULL, 0, -21.0 * s);
    CGPathAddLineToPoint(path, NULL, 5.5 * s, -16.5 * s);
    CGPathAddLineToPoint(path, NULL, 10.0 * s, -24.5 * s);
    CGPathAddLineToPoint(path, NULL, 13.5 * s, -22.5 * s);
    CGPathAddLineToPoint(path, NULL, 9.0 * s, -14.5 * s);
    CGPathAddLineToPoint(path, NULL, 15.5 * s, -14.5 * s);
    CGPathCloseSubpath(path);
    return path;
}

static void DrawCursorAtContextPoint(CGContextRef ctx, CGPoint pt, CGFloat size, CGFloat alpha) {
    CGPathRef path = CreateMacCursorPath(size);
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, pt.x, pt.y);

    if (alpha > 0.45) {
        CGContextSetShadowWithColor(ctx, CGSizeMake(1.5, -2.5), 3.5, [NSColor colorWithWhite:0.0 alpha:0.35 * alpha].CGColor);
    } else {
        CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);
    }

    CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, alpha);
    CGContextAddPath(ctx, path);
    CGContextFillPath(ctx);

    CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);
    CGContextSetRGBStrokeColor(ctx, 0.06, 0.06, 0.08, alpha);
    CGContextSetLineWidth(ctx, MAX(1.2, size / 16.0));
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextAddPath(ctx, path);
    CGContextStrokePath(ctx);

    CGContextRestoreGState(ctx);
    CGPathRelease(path);
}

static void ApplyMotionBlurToPixelBuffer(
    uint8_t * __restrict baseAddress,
    size_t width,
    size_t height,
    size_t bytesPerRow,
    uint8_t * __restrict prevRaw,
    BOOL *hasHistory,
    CSVideoMotionBlurMode mode
) {
    if (mode == CSVideoMotionBlurModeOff || baseAddress == NULL || prevRaw == NULL) {
        return;
    }

    if (!(*hasHistory)) {
        for (size_t y = 0; y < height; y++) {
            uint8_t *rowSrc = baseAddress + y * bytesPerRow;
            uint8_t *rowRaw = prevRaw + y * width * 4;
            memcpy(rowRaw, rowSrc, width * 4);
        }
        *hasHistory = YES;
        return;
    }

    // 1. Fast scroll / scene motion detection across an 80x50 sample grid (4,000 sample points)
    // When scrolling down a webpage, thousands of pixels shift position simultaneously.
    // Blending stationary coordinates (x,y) during scrolling creates ugly ghosting and perceived lag.
    // By detecting scroll motion (> 5% of screen changing), we preserve 100% razor-sharp,
    // instantaneous clarity with zero ghosting and zero lag!
    const size_t sampleCols = 80;
    const size_t sampleRows = 50;
    const size_t totalSamples = sampleCols * sampleRows;
    const size_t stepX = width / sampleCols;
    const size_t stepY = height / sampleRows;
    size_t changedSamples = 0;

    for (size_t sy = 0; sy < sampleRows; sy++) {
        size_t y = sy * stepY;
        const uint8_t *rowSrc = baseAddress + y * bytesPerRow;
        const uint8_t *rowRaw = prevRaw + y * width * 4;
        for (size_t sx = 0; sx < sampleCols; sx++) {
            size_t x = sx * stepX;
            size_t i = x * 4;
            int d = abs((int)rowSrc[i]   - (int)rowRaw[i]) +
                    abs((int)rowSrc[i+1] - (int)rowRaw[i+1]) +
                    abs((int)rowSrc[i+2] - (int)rowRaw[i+2]);
            if (d > 22) {
                changedSamples++;
            }
        }
    }

    BOOL isScrolling = (changedSamples > (totalSamples * 5 / 100)); // > 5% changed

    if (isScrolling) {
        // Fast scroll active: update prevRaw for baseline continuity, but DO NOT blend baseAddress!
        // This guarantees ZERO ghosting and ZERO lag when scrolling down webpages!
        for (size_t y = 0; y < height; y++) {
            uint8_t *rowSrc = baseAddress + y * bytesPerRow;
            uint8_t *rowRaw = prevRaw + y * width * 4;
            memcpy(rowRaw, rowSrc, width * 4);
        }
        return;
    }

    // 2. Subtle local shutter blur (non-scrolling, local movements only)
    float blendFactor = 0.28f;
    if (mode == CSVideoMotionBlurModeCinematic) {
        blendFactor = 0.40f;
    } else if (mode == CSVideoMotionBlurModeHeavy) {
        blendFactor = 0.50f;
    }

    uint32_t wHist = (uint32_t)(blendFactor * 256.0f + 0.5f);
    uint32_t wCurr = 256 - wHist;
    const int threshold = 14;

    size_t chunks = 4;
    size_t rowsPerChunk = (height + chunks - 1) / chunks;

    dispatch_apply(chunks, dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^(size_t c) {
        size_t yStart = c * rowsPerChunk;
        size_t yEnd = MIN(height, yStart + rowsPerChunk);
        for (size_t y = yStart; y < yEnd; y++) {
            uint8_t *rowSrc = baseAddress + y * bytesPerRow;
            uint8_t *rowRaw = prevRaw + y * width * 4;

            for (size_t x = 0; x < width; x++) {
                size_t i = x * 4;
                uint8_t cb = rowSrc[i];
                uint8_t cg = rowSrc[i+1];
                uint8_t cr = rowSrc[i+2];

                uint8_t rb = rowRaw[i];
                uint8_t rg = rowRaw[i+1];
                uint8_t rr = rowRaw[i+2];

                int d = abs((int)cb - (int)rb) + abs((int)cg - (int)rg) + abs((int)cr - (int)rr);

                // Update raw baseline with current pristine pixel (NO IIR feedback to prevent lingering ghosts!)
                rowRaw[i]   = cb;
                rowRaw[i+1] = cg;
                rowRaw[i+2] = cr;

                if (d > threshold) {
                    // Blend current pixel with immediate previous raw pixel (FIR 1-frame shutter exposure)
                    uint8_t nb = (uint8_t)(((uint32_t)cb * wCurr + (uint32_t)rb * wHist + 128) >> 8);
                    uint8_t ng = (uint8_t)(((uint32_t)cg * wCurr + (uint32_t)rg * wHist + 128) >> 8);
                    uint8_t nr = (uint8_t)(((uint32_t)cr * wCurr + (uint32_t)rr * wHist + 128) >> 8);

                    rowSrc[i]   = nb;
                    rowSrc[i+1] = ng;
                    rowSrc[i+2] = nr;
                }
            }
        }
    });
}

@implementation CSRecordingOptions

+ (instancetype)optionsFromPreferences {
    CSRecordingOptions *options = [[self alloc] init];
    options.microphone = [CSPrefs boolForKey:CSRecordMicrophoneKey];
    options.microphoneDeviceID = [CSPrefs stringForKey:CSMicrophoneDeviceIDKey];
    options.systemAudio = [CSPrefs boolForKey:CSRecordSystemAudioKey];
    options.faceCam = [CSPrefs boolForKey:CSRecordCameraKey];
    options.framesPerSecond = [CSPrefs integerForKey:CSVideoFPSKey] == 30 ? 30 : 60;
    options.showsCursor = [CSPrefs boolForKey:CSVideoRecordCursorKey];
    options.usesHEVC = [CSPrefs boolForKey:CSVideoHEVCKey];
    options.motionBlur = (CSVideoMotionBlurMode)MIN(3, MAX(0, [CSPrefs integerForKey:CSVideoMotionBlurKey]));
    return options;
}

@end

@interface VideoRecorder () <AVCaptureAudioDataOutputSampleBufferDelegate, SCStreamOutput, SCStreamDelegate>
@property (atomic, readwrite) BOOL isRecording;
@property (atomic, readwrite) BOOL isPaused;
@end

// Everything below is only touched on `_queue`, except where noted.
//
// Timing: ScreenCaptureKit, the microphone and CACurrentMediaTime all run on the host clock. The first video
// frame is time zero for the file, and every other timestamp, picture or sound, is placed relative to it.
// That is what keeps the voice in step with the picture.
@implementation VideoRecorder {
    dispatch_queue_t _queue;
    dispatch_queue_t _micControlQueue;
    CGRect _captureRect;
    NSInteger _width, _height;

    AVAssetWriter *_writer;
    AVAssetWriterInput *_videoInput;
    AVAssetWriterInputPixelBufferAdaptor *_adaptor;
    AVAssetWriterInput *_micInput;
    AVAssetWriterInput *_systemInput;
    AVCaptureSession *_micSession;
    id _stream;
    dispatch_source_t _frameTimer;

    CMTime _zero;               // host time of the first frame
    BOOL _hasZero;
    CMTime _pausedTotal;
    CMTime _pauseStarted;
    CMTime _resumeHostTime;
    CMTime _lastVideoTime;
    CMTime _lastMicTime, _lastSystemTime;
    CVPixelBufferRef _lastFrame;

    OSType _pixelFormat;
    uint8_t *_blurHistory;
    BOOL _hasBlurHistory;
    CGWindowID _faceCamWindowID;
}

+ (void)requestMicrophoneAccessIfNeeded:(void (^)(BOOL granted))completion {
    if (getenv("CS_TEST_MODE") != NULL) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(NO);
            }
        });
        return;
    }
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (status == AVAuthorizationStatusAuthorized) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(YES);
            }
        });
    } else if (status == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(granted);
                }
            });
        }];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(NO);
            }
        });
    }
}

- (instancetype)initWithScreenRect:(NSRect)screenRect options:(CSRecordingOptions *)options {
    if ((self = [super init])) {
        _screenRect = screenRect;
        _options = options;
        _faceCamWindowID = options.faceCamWindowID;
        _captureRect = CGRectForScreenRect(screenRect);
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0);
        _queue = dispatch_queue_create("com.choxieshoot.recorder", attr);
        _micControlQueue = dispatch_queue_create("com.choxieshoot.recorder.mic-ctrl", DISPATCH_QUEUE_SERIAL);
        _lastVideoTime = _lastMicTime = _lastSystemTime = kCMTimeInvalid;
        _resumeHostTime = kCMTimeInvalid;
        _pausedTotal = kCMTimeZero;
    }
    return self;
}

- (void)dealloc {
    if (_lastFrame != NULL) {
        CVPixelBufferRelease(_lastFrame);
    }
    free(_blurHistory);
}

static CMTime HostNow(void) {
    return CMClockGetTime(CMClockGetHostTimeClock());
}

/// Host time to time in the file, or invalid if it falls before the first frame.
- (CMTime)fileTimeForHostTime:(CMTime)host {
    if (!_hasZero) {
        return kCMTimeInvalid;
    }
    CMTime time = CMTimeSubtract(CMTimeSubtract(host, _zero), _pausedTotal);
    return CMTimeCompare(time, kCMTimeZero) >= 0 ? CMTimeConvertScale(time, 60000, kCMTimeRoundingMethod_Default) : kCMTimeInvalid;
}

#pragma mark - Start

- (NSScreen *)targetScreen {
    NSPoint centre = NSMakePoint(NSMidX(self.screenRect), NSMidY(self.screenRect));
    for (NSScreen *screen in [NSScreen screens]) {
        if (NSPointInRect(centre, screen.frame)) {
            return screen;
        }
    }
    return [NSScreen mainScreen];
}

- (BOOL)startRecordingWithError:(NSError * _Nullable * _Nullable)error {
    if (self.isRecording) {
        return YES;
    }
    BOOL testMode = getenv("CS_TEST_MODE") != NULL;
    CGFloat scale = MAX(1.0, [self targetScreen].backingScaleFactor);
    CGFloat width = NSWidth(self.screenRect) * scale, height = NSHeight(self.screenRect) * scale;
    CGFloat shrink = MIN(1.0, 3840.0 / MAX(width, height));
    _width = MAX(64, (NSInteger)round(width * shrink / 2.0) * 2);
    _height = MAX(64, (NSInteger)round(height * shrink / 2.0) * 2);

    NSString *name = [NSString stringWithFormat:@"Choxieshoot-Recording-%@.mp4", [NSUUID.UUID.UUIDString substringToIndex:8]];
    _outputURL = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:name];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:_outputURL fileType:AVFileTypeMPEG4 error:error];
    if (writer == nil) {
        return NO;
    }
    writer.shouldOptimizeForNetworkUse = YES;

    NSInteger fps = self.options.framesPerSecond;
    BOOL hevc = self.options.usesHEVC;
    double bitsPerPixel = (fps >= 60 ? 6.0 : 4.0) * (hevc ? 0.55 : 1.0);
    NSMutableDictionary *compression = [@{
        AVVideoAverageBitRateKey: @(MAX(2000000.0, (double)_width * (double)_height * bitsPerPixel)),
        AVVideoMaxKeyFrameIntervalDurationKey: @1.0,
        AVVideoExpectedSourceFrameRateKey: @(fps)
    } mutableCopy];
    if (!hevc) {
        compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel;
    }
    _videoInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: hevc ? AVVideoCodecTypeHEVC : AVVideoCodecTypeH264,
        AVVideoWidthKey: @(_width),
        AVVideoHeightKey: @(_height),
        AVVideoColorPropertiesKey: @{
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
        },
        AVVideoCompressionPropertiesKey: compression
    }];
    _videoInput.expectsMediaDataInRealTime = YES;
    if (![writer canAddInput:_videoInput]) {
        if (error != NULL) {
            *error = RecorderError(101, @"This Mac cannot encode video at this size.");
        }
        return NO;
    }
    [writer addInput:_videoInput];

    // The camera-style format the encoder wants saves a conversion per frame. Motion blur needs RGB.
    BOOL direct = !testMode && self.options.motionBlur == CSVideoMotionBlurModeOff;
    if (@available(macOS 12.3, *)) {} else { direct = NO; }
    _pixelFormat = direct ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange : kCVPixelFormatType_32BGRA;
    _adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:_videoInput
        sourcePixelBufferAttributes:nil];

    if (!testMode) {
        if (self.options.microphone) {
            [self addMicrophoneToWriter:writer];
        }
        if (@available(macOS 13.0, *)) {
            if (self.options.systemAudio) {
                _systemInput = [self addAudioInputToWriter:writer channels:2];
            }
        }
    }
    if (![writer startWriting]) {
        if (error != NULL) {
            *error = writer.error ?: RecorderError(102, @"The video file could not be created.");
        }
        return NO;
    }
    [writer startSessionAtSourceTime:kCMTimeZero];
    _writer = writer;
    if (self.options.motionBlur != CSVideoMotionBlurModeOff) {
        _blurHistory = malloc((size_t)_width * (size_t)_height * 4);
    }
    self.isPaused = NO;
    self.isRecording = YES;

    if (_micSession != nil) {
        AVCaptureSession *session = _micSession;
        dispatch_async(_micControlQueue, ^{
            // Warm up CoreAudio hardware off `_queue` so frame delivery is never stalled.
            [session startRunning];
            if (!testMode) {
                dispatch_async(self->_queue, ^{
                    if (!self.isRecording) {
                        return;
                    }
                    if (@available(macOS 12.3, *)) {
                        [self startStream];
                        return;
                    }
                    [self startFrameTimer];
                });
            }
        });
        if (!testMode) {
            return YES;
        }
    }
    if (!testMode) {
        if (@available(macOS 12.3, *)) {
            [self startStream];
            return YES;
        }
    }
    [self startFrameTimer];
    return YES;
}

- (nullable AVAssetWriterInput *)addAudioInputToWriter:(AVAssetWriter *)writer channels:(NSInteger)channels {
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:@{
        AVFormatIDKey: @(kAudioFormatMPEG4AAC),
        AVSampleRateKey: @48000.0,
        AVNumberOfChannelsKey: @(channels),
        AVEncoderBitRateKey: @(channels == 1 ? 96000 : 160000)
    }];
    input.expectsMediaDataInRealTime = YES;
    if (![writer canAddInput:input]) {
        return nil;
    }
    [writer addInput:input];
    return input;
}

- (void)addMicrophoneToWriter:(AVAssetWriter *)writer {
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) {
        return;
    }
    AVCaptureDevice *device = nil;
    if (self.options.microphoneDeviceID.length > 0) {
        AVCaptureDevice *preferred = [AVCaptureDevice deviceWithUniqueID:self.options.microphoneDeviceID];
        if (preferred != nil && [preferred hasMediaType:AVMediaTypeAudio]) {
            device = preferred;
        }
    }
    if (device == nil) {
        device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
    }
    AVCaptureDeviceInput *source = device != nil ? [AVCaptureDeviceInput deviceInputWithDevice:device error:nil] : nil;
    AVCaptureSession *session = [[AVCaptureSession alloc] init];
    AVCaptureAudioDataOutput *output = [[AVCaptureAudioDataOutput alloc] init];
    [output setSampleBufferDelegate:self queue:_queue];
    if (source == nil || ![session canAddInput:source] || ![session canAddOutput:output]) {
        return;
    }
    [session addInput:source];
    [session addOutput:output];
    _micInput = [self addAudioInputToWriter:writer channels:1];
    _micSession = _micInput != nil ? session : nil;
}

- (void)startStream API_AVAILABLE(macos(12.3)) {
    [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent *content, NSError *error) {
        dispatch_async(self->_queue, ^{
            // Stop may have been pressed while macOS was still answering.
            if (!self.isRecording) {
                return;
            }
            if (content.displays.count == 0) {
                [self startFrameTimer];
                return;
            }
            [self startStreamWithContent:content];
        });
    }];
}

- (SCContentFilter *)contentFilterForContent:(SCShareableContent *)content display:(SCDisplay *)display API_AVAILABLE(macos(12.3)) {
    // Leave the whole app out, except the face cam bubble window when active.
    NSMutableArray<SCRunningApplication *> *own = [NSMutableArray array];
    for (SCRunningApplication *app in content.applications) {
        if (app.processID == getpid()) {
            [own addObject:app];
        }
    }
    NSMutableArray<SCWindow *> *excepted = [NSMutableArray array];
    if (_faceCamWindowID != kCGNullWindowID) {
        for (SCWindow *win in content.windows) {
            if (win.windowID == _faceCamWindowID) {
                [excepted addObject:win];
                break;
            }
        }
    }
    return [[SCContentFilter alloc] initWithDisplay:display excludingApplications:own exceptingWindows:excepted];
}

- (void)updateFaceCamWindowID:(CGWindowID)windowID {
    dispatch_async(_queue, ^{
        self->_faceCamWindowID = windowID;
        if (@available(macOS 12.3, *)) {
            SCStream *stream = self->_stream;
            if (stream == nil || !self.isRecording) {
                return;
            }
            [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent *content, NSError *error) {
                dispatch_async(self->_queue, ^{
                    if (self->_stream != stream || !self.isRecording || content.displays.count == 0) {
                        return;
                    }
                    CGPoint centre = CGPointMake(CGRectGetMidX(self->_captureRect), CGRectGetMidY(self->_captureRect));
                    SCDisplay *display = content.displays.firstObject;
                    for (SCDisplay *candidate in content.displays) {
                        if (CGRectContainsPoint(candidate.frame, centre)) {
                            display = candidate;
                            break;
                        }
                    }
                    SCContentFilter *filter = [self contentFilterForContent:content display:display];
                    [stream updateContentFilter:filter completionHandler:nil];
                });
            }];
        }
    });
}

- (void)startStreamWithContent:(SCShareableContent *)content API_AVAILABLE(macos(12.3)) {
    CGPoint centre = CGPointMake(CGRectGetMidX(_captureRect), CGRectGetMidY(_captureRect));
    SCDisplay *display = content.displays.firstObject;
    for (SCDisplay *candidate in content.displays) {
        if (CGRectContainsPoint(candidate.frame, centre)) {
            display = candidate;
            break;
        }
    }
    SCContentFilter *filter = [self contentFilterForContent:content display:display];

    SCStreamConfiguration *config = [[SCStreamConfiguration alloc] init];
    // `sourceRect` is measured from the corner of the display being recorded, not of the main one.
    config.sourceRect = CGRectOffset(_captureRect, -display.frame.origin.x, -display.frame.origin.y);
    config.width = (size_t)_width;
    config.height = (size_t)_height;
    config.minimumFrameInterval = CMTimeMake(1, (int32_t)self.options.framesPerSecond);
    config.queueDepth = 5;
    config.pixelFormat = _pixelFormat;
    config.showsCursor = self.options.showsCursor;
    // Without these the wide-gamut colours of the display are stored unlabelled and look washed out elsewhere.
    config.colorSpaceName = kCGColorSpaceSRGB;
    config.colorMatrix = kCGDisplayStreamYCbCrMatrix_ITU_R_709_2;
    if (@available(macOS 13.0, *)) {
        config.capturesAudio = _systemInput != nil;
        config.excludesCurrentProcessAudio = YES;
        config.sampleRate = 48000;
        config.channelCount = 2;
    }

    SCStream *stream = [[SCStream alloc] initWithFilter:filter configuration:config delegate:self];
    NSError *error = nil;
    BOOL ready = [stream addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:_queue error:&error];
    if (@available(macOS 13.0, *)) {
        if (ready && _systemInput != nil) {
            [stream addStreamOutput:self type:SCStreamOutputTypeAudio sampleHandlerQueue:_queue error:nil];
        }
    }
    if (!ready) {
        [self startFrameTimer];
        return;
    }
    _stream = stream;
    [stream startCaptureWithCompletionHandler:^(NSError *startError) {
        if (startError == nil) {
            return;
        }
        dispatch_async(self->_queue, ^{
            self->_stream = nil;
            if (self.isRecording) {
                [self startFrameTimer];
            }
        });
    }];
}

#pragma mark - Pictures

/// Appends a frame at a host time. Frames that arrive faster than the file can take are dropped.
- (BOOL)appendFrame:(CVPixelBufferRef)frame hostTime:(CMTime)host {
    if (!_hasZero) {
        _zero = host;
        _hasZero = YES;
    }
    CMTime time = [self fileTimeForHostTime:host];
    if (CMTIME_IS_INVALID(time) || !_videoInput.isReadyForMoreMediaData ||
        (CMTIME_IS_VALID(_lastVideoTime) && CMTimeCompare(time, _lastVideoTime) <= 0)) {
        return NO;
    }
    if (![_adaptor appendPixelBuffer:frame withPresentationTime:time]) {
        return NO;
    }
    _lastVideoTime = time;
    if (_lastFrame != frame) {
        CVPixelBufferRetain(frame);
        if (_lastFrame != NULL) {
            CVPixelBufferRelease(_lastFrame);
        }
        _lastFrame = frame;
    }
    return YES;
}

- (void)blurFrame:(CVPixelBufferRef)frame {
    if (_blurHistory == NULL || CVPixelBufferGetPixelFormatType(frame) != kCVPixelFormatType_32BGRA) {
        return;
    }
    CVPixelBufferLockBaseAddress(frame, 0);
    ApplyMotionBlurToPixelBuffer(CVPixelBufferGetBaseAddress(frame), (size_t)_width, (size_t)_height,
                                 CVPixelBufferGetBytesPerRow(frame), _blurHistory, &_hasBlurHistory, self.options.motionBlur);
    CVPixelBufferUnlockBaseAddress(frame, 0);
}

- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type API_AVAILABLE(macos(12.3)) {
    if (!self.isRecording || self.isPaused || _writer.status != AVAssetWriterStatusWriting || !CMSampleBufferDataIsReady(sample)) {
        return;
    }
    if (@available(macOS 13.0, *)) {
        if (type == SCStreamOutputTypeAudio) {
            [self appendAudio:sample hostTime:CMSampleBufferGetPresentationTimeStamp(sample) to:_systemInput last:&_lastSystemTime];
            return;
        }
    }
    if (type != SCStreamOutputTypeScreen) {
        return;
    }
    // Nil when nothing on screen changed. The gap is fine: the previous frame simply lasts longer.
    CVPixelBufferRef frame = CMSampleBufferGetImageBuffer(sample);
    if (frame != NULL) {
        [self blurFrame:frame];
        [self appendFrame:frame hostTime:CMSampleBufferGetPresentationTimeStamp(sample)];
    }
}

- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error API_AVAILABLE(macos(12.3)) {
    dispatch_async(_queue, ^{
        if (self->_stream != stream || !self.isRecording) {
            return;
        }
        // The user ended it from the macOS menu bar, or the display went away. Keep what we have.
        self->_stream = nil;
        void (^block)(void) = self.onInterrupted;
        if (block != nil) {
            dispatch_async(dispatch_get_main_queue(), block);
        }
    });
}

/// Older systems, and automated tests, take plain screenshots on a timer.
- (void)startFrameTimer {
    if (_frameTimer != nil) {
        return;
    }
    // This path draws into RGB buffers only.
    if (_pixelFormat != kCVPixelFormatType_32BGRA) {
        _pixelFormat = kCVPixelFormatType_32BGRA;
    }
    _frameTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, _queue);
    dispatch_source_set_timer(_frameTimer, DISPATCH_TIME_NOW, NSEC_PER_SEC / (uint64_t)self.options.framesPerSecond, NSEC_PER_MSEC);
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(_frameTimer, ^{ [weakSelf captureFrameOnTimer]; });
    dispatch_resume(_frameTimer);
}

- (void)captureFrameOnTimer {
    if (!self.isRecording || self.isPaused || _writer.status != AVAssetWriterStatusWriting) {
        return;
    }
    @autoreleasepool {
        CMTime now = HostNow();
        CVPixelBufferRef frame = NULL;
        NSDictionary *attributes = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}, (id)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES};
        if (CVPixelBufferCreate(NULL, (size_t)_width, (size_t)_height, kCVPixelFormatType_32BGRA,
                                (__bridge CFDictionaryRef)attributes, &frame) != kCVReturnSuccess) {
            return;
        }
        CGImageRef image = CGWindowListCreateImage(_captureRect, kCGWindowListOptionOnScreenOnly, kCGNullWindowID,
                                                   kCGWindowImageBestResolution);
        CVPixelBufferLockBaseAddress(frame, 0);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(frame), (size_t)_width, (size_t)_height, 8,
                                                     CVPixelBufferGetBytesPerRow(frame), space,
                                                     kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
        CGColorSpaceRelease(space);
        if (context != NULL) {
            if (image != NULL) {
                CGContextDrawImage(context, CGRectMake(0, 0, _width, _height), image);
            } else {
                // No permission (CI): a moving bar, so tests still have something to encode.
                CGFloat x = fmod(CMTimeGetSeconds(now), 1.0) * _width * 0.75;
                CGContextSetRGBFillColor(context, 0.06, 0.08, 0.08, 1.0);
                CGContextFillRect(context, CGRectMake(0, 0, _width, _height));
                CGContextSetRGBFillColor(context, 0.17, 0.77, 0.68, 1.0);
                CGContextFillRect(context, CGRectMake(x, _height * 0.35, _width * 0.25, _height * 0.3));
            }
            if (self.options.showsCursor) {
                NSPoint mouse = [NSEvent mouseLocation];
                CGFloat s = _width / NSWidth(self.screenRect);
                DrawCursorAtContextPoint(context, CGPointMake((mouse.x - NSMinX(self.screenRect)) * s,
                                                              (mouse.y - NSMinY(self.screenRect)) * s), 22.0 * s, 1.0);
            }
            CGContextRelease(context);
        }
        CVPixelBufferUnlockBaseAddress(frame, 0);
        CGImageRelease(image);
        [self blurFrame:frame];
        [self appendFrame:frame hostTime:now];
        CVPixelBufferRelease(frame);
    }
}

#pragma mark - Sound

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)sample fromConnection:(AVCaptureConnection *)connection {
    if (!self.isRecording || self.isPaused || _writer.status != AVAssetWriterStatusWriting || !CMSampleBufferDataIsReady(sample)) {
        return;
    }
    CMTime time = CMSampleBufferGetPresentationTimeStamp(sample);
    CMClockRef clock = NULL;
    if (@available(macOS 12.3, *)) {
        clock = _micSession.synchronizationClock;
    } else {
        clock = _micSession.masterClock;
    }
    if (clock != NULL) {
        time = CMSyncConvertTime(time, clock, CMClockGetHostTimeClock());
    }
    [self appendAudio:sample hostTime:time to:_micInput last:&_lastMicTime];
}

- (BOOL)appendAudio:(CMSampleBufferRef)sample hostTime:(CMTime)host to:(AVAssetWriterInput *)input last:(CMTime *)last {
    if (input == nil || !_hasZero || !input.isReadyForMoreMediaData) {
        return NO;
    }
    if (CMTIME_IS_VALID(_resumeHostTime) && CMTimeCompare(host, _resumeHostTime) < 0) {
        return NO;
    }

    CMTime rawRel = CMTimeSubtract(CMTimeSubtract(host, _zero), _pausedTotal);
    double relSec = CMTimeGetSeconds(rawRel);

    CMTime dur = CMSampleBufferGetDuration(sample);
    if (!CMTIME_IS_VALID(dur) || CMTIME_IS_INDEFINITE(dur) || CMTimeGetSeconds(dur) <= 0.0) {
        CMItemCount numSamples = CMSampleBufferGetNumSamples(sample);
        double sampleRate = 48000.0;
        CMFormatDescriptionRef fmt = CMSampleBufferGetFormatDescription(sample);
        if (fmt != NULL) {
            const AudioStreamBasicDescription *asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmt);
            if (asbd != NULL && asbd->mSampleRate > 0.0) {
                sampleRate = asbd->mSampleRate;
            }
        }
        CMTimeScale fallbackScale = (CMTimeScale)llround(sampleRate);
        if (fallbackScale <= 0 || fallbackScale > 192000) fallbackScale = 48000;
        dur = CMTimeMake((int64_t)numSamples, fallbackScale);
    }
    double durSec = CMTimeGetSeconds(dur);
    if (durSec <= 0.0) {
        return NO;
    }

    // Use the audio buffer's own sample-rate timescale (e.g. 44100 or 48000) to avoid sub-sample rounding drift.
    CMTimeScale targetScale = (dur.timescale > 0 && dur.timescale <= 192000) ? dur.timescale : 48000;

    // First-packet straddle handling: do not drop an opening packet that starts slightly before t=0.
    if (relSec < 0.0) {
        if (relSec + durSec <= 0.002) {
            return NO;
        }
        if (CMTIME_IS_INVALID(*last) && relSec >= -0.015) {
            relSec = 0.0;
        } else {
            return NO;
        }
    }

    CMTime time = CMTimeMakeWithSeconds(relSec, targetScale);
    dur = CMTimeConvertScale(dur, targetScale, kCMTimeRoundingMethod_Default);

    // Jitter-proof continuity: snap tiny clock conversion overlaps/gaps (<= 25 ms) to *last so contiguous
    // packets are never silently dropped while long-term drift remains strictly bounded.
    if (CMTIME_IS_VALID(*last)) {
        double gapSec = CMTimeGetSeconds(CMTimeSubtract(time, *last));
        if (gapSec + durSec <= 0.001) {
            return NO;
        }
        if (fabs(gapSec) <= 0.025) {
            time = *last;
        } else if (gapSec < -0.025) {
            if (gapSec + durSec > 0.005) {
                time = *last;
            } else {
                return NO;
            }
        }
    }

    CMItemCount count = 0;
    CMSampleBufferGetSampleTimingInfoArray(sample, 0, NULL, &count);
    if (count < 1) {
        return NO;
    }
    CMSampleTimingInfo *timing = calloc((size_t)count, sizeof(CMSampleTimingInfo));
    CMSampleBufferGetSampleTimingInfoArray(sample, count, timing, &count);
    CMTime origFirst = timing[0].presentationTimeStamp;
    timing[0].presentationTimeStamp = time;
    timing[0].decodeTimeStamp = kCMTimeInvalid;
    for (CMItemCount i = 1; i < count; i++) {
        CMTime offset = CMTimeSubtract(timing[i].presentationTimeStamp, origFirst);
        timing[i].presentationTimeStamp = CMTimeAdd(time, CMTimeConvertScale(offset, time.timescale, kCMTimeRoundingMethod_Default));
        timing[i].decodeTimeStamp = kCMTimeInvalid;
    }
    BOOL appended = NO;
    CMSampleBufferRef moved = NULL;
    if (CMSampleBufferCreateCopyWithNewTiming(NULL, sample, count, timing, &moved) == noErr && moved != NULL) {
        if ([input appendSampleBuffer:moved]) {
            *last = CMTimeAdd(time, dur);
            appended = YES;
        }
        CFRelease(moved);
    }
    free(timing);
    return appended;
}

#pragma mark - Pause, stop, cancel

- (void)pauseRecording {
    dispatch_sync(_queue, ^{
        if (self.isRecording && !self.isPaused) {
            self->_pauseStarted = HostNow();
            self.isPaused = YES;
        }
    });
}

- (void)resumeRecording {
    dispatch_sync(_queue, ^{
        if (self.isRecording && self.isPaused) {
            CMTime now = HostNow();
            // Before the first frame there is nothing to take the pause out of.
            if (self->_hasZero) {
                self->_pausedTotal = CMTimeAdd(self->_pausedTotal, CMTimeSubtract(now, self->_pauseStarted));
            }
            self->_resumeHostTime = now;
            self.isPaused = NO;
        }
    });
}

/// Stops every source, then calls `block` on the queue once nothing more can arrive.
- (void)shutDownSourcesThen:(dispatch_block_t)block {
    if (_frameTimer != nil) {
        dispatch_source_cancel(_frameTimer);
        _frameTimer = nil;
    }
    dispatch_group_t group = dispatch_group_create();
    if (_micSession != nil) {
        AVCaptureSession *mic = _micSession;
        _micSession = nil;
        dispatch_group_enter(group);
        dispatch_async(_micControlQueue, ^{
            // `self.isRecording` is already NO, so any in-flight sample callback returns immediately.
            [mic stopRunning];
            dispatch_group_leave(group);
        });
    }
    if (_stream != nil) {
        if (@available(macOS 12.3, *)) {
            SCStream *stream = _stream;
            _stream = nil;
            dispatch_group_enter(group);
            [stream stopCaptureWithCompletionHandler:^(NSError *error) {
                dispatch_group_leave(group);
            }];
        } else {
            _stream = nil;
        }
    }
    dispatch_group_notify(group, _queue, block);
}

- (void)releaseWriter {
    _writer = nil;
    _videoInput = _micInput = _systemInput = nil;
    _adaptor = nil;
    if (_lastFrame != NULL) {
        CVPixelBufferRelease(_lastFrame);
        _lastFrame = NULL;
    }
    free(_blurHistory);
    _blurHistory = NULL;
}

- (void)stopRecordingWithCompletion:(VideoRecorderCompletionBlock)completion {
    dispatch_async(_queue, ^{
        void (^finish)(NSURL *, NSError *) = ^(NSURL *url, NSError *error) {
            [self releaseWriter];
            if (url == nil && self.outputURL != nil) {
                [[NSFileManager defaultManager] removeItemAtURL:self.outputURL error:nil];
            }
            dispatch_async(dispatch_get_main_queue(), ^{ completion(url, error); });
        };
        if (!self.isRecording) {
            finish(nil, RecorderError(103, @"Nothing is being recorded."));
            return;
        }
        CMTime end = self.isPaused ? self->_pauseStarted : HostNow();
        self.isRecording = NO;
        self.isPaused = NO;
        [self shutDownSourcesThen:^{
            if (!self->_hasZero || self->_lastFrame == NULL || self->_writer.status != AVAssetWriterStatusWriting) {
                finish(nil, self->_writer.error ?: RecorderError(104, @"The recording was too short to contain any picture."));
                return;
            }
            // If the screen was still at the end, no frame marks it. Repeat the last one so the length is right.
            for (int i = 0; i < 50 && !self->_videoInput.isReadyForMoreMediaData; i++) {
                usleep(2000);
            }
            [self appendFrame:self->_lastFrame hostTime:end];
            [self->_videoInput markAsFinished];
            [self->_micInput markAsFinished];
            [self->_systemInput markAsFinished];
            CMTime endTime = [self fileTimeForHostTime:end];
            CMTime minimum = CMTimeAdd(self->_lastVideoTime, CMTimeMake(1, 60));
            [self->_writer endSessionAtSourceTime:CMTIME_IS_VALID(endTime) ? CMTimeMaximum(endTime, minimum) : minimum];
            AVAssetWriter *writer = self->_writer;
            [writer finishWritingWithCompletionHandler:^{
                dispatch_async(self->_queue, ^{
                    BOOL ok = writer.status == AVAssetWriterStatusCompleted;
                    finish(ok ? self.outputURL : nil, ok ? nil : writer.error);
                });
            }];
        }];
    });
}

- (void)cancelRecording {
    dispatch_async(_queue, ^{
        self.isRecording = NO;
        self.isPaused = NO;
        [self shutDownSourcesThen:^{
            if (self->_writer.status == AVAssetWriterStatusWriting) {
                [self->_writer cancelWriting];
            }
            [self releaseWriter];
            if (self.outputURL != nil) {
                [[NSFileManager defaultManager] removeItemAtURL:self.outputURL error:nil];
            }
        }];
    });
}

#pragma mark - Synthetic A-V sync verification helper

+ (nullable NSURL *)runSyntheticAVSyncTestWithSampleRate:(double)sampleRate
                                           appendedCount:(NSInteger *)outAppended
                                           expectedCount:(NSInteger *)outExpected
                                                   error:(NSError * _Nullable * _Nullable)error {
    NSInteger width = 320, height = 240, fps = 30;
    NSString *name = [NSString stringWithFormat:@"Choxieshoot-SyncTest-%d-%@.mp4",
                      (int)llround(sampleRate), [NSUUID.UUID.UUIDString substringToIndex:6]];
    NSURL *outURL = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:name];
    [[NSFileManager defaultManager] removeItemAtURL:outURL error:nil];

    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:outURL fileType:AVFileTypeMPEG4 error:error];
    if (writer == nil) {
        return nil;
    }
    writer.shouldOptimizeForNetworkUse = YES;

    AVAssetWriterInput *vIn = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecTypeH264,
        AVVideoWidthKey: @(width),
        AVVideoHeightKey: @(height)
    }];
    vIn.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor =
        [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:vIn
                                                                        sourcePixelBufferAttributes:nil];

    AVAssetWriterInput *aIn = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:@{
        AVFormatIDKey: @(kAudioFormatMPEG4AAC),
        AVSampleRateKey: @(sampleRate),
        AVNumberOfChannelsKey: @1,
        AVEncoderBitRateKey: @96000
    }];
    aIn.expectsMediaDataInRealTime = NO;

    if (![writer canAddInput:vIn] || ![writer canAddInput:aIn]) {
        if (error) *error = RecorderError(190, @"Cannot add synthetic test inputs.");
        return nil;
    }
    [writer addInput:vIn];
    [writer addInput:aIn];
    if (![writer startWriting]) {
        if (error) *error = writer.error;
        return nil;
    }
    [writer startSessionAtSourceTime:kCMTimeZero];

    CSRecordingOptions *opts = [[CSRecordingOptions alloc] init];
    opts.framesPerSecond = fps;
    VideoRecorder *rec = [[VideoRecorder alloc] initWithScreenRect:NSMakeRect(0, 0, width, height) options:opts];
    rec->_width = width;
    rec->_height = height;
    rec->_writer = writer;
    rec->_videoInput = vIn;
    rec->_adaptor = adaptor;
    rec->_micInput = aIn;
    rec.isRecording = YES;

    // Create one reusable pixel buffer.
    CVPixelBufferRef pb = NULL;
    NSDictionary *pbAttrs = @{(id)kCVPixelBufferCGImageCompatibilityKey: @YES,
                              (id)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES};
    CVPixelBufferCreate(NULL, (size_t)width, (size_t)height, kCVPixelFormatType_32BGRA,
                        (__bridge CFDictionaryRef)pbAttrs, &pb);
    CVPixelBufferLockBaseAddress(pb, 0);
    memset(CVPixelBufferGetBaseAddress(pb), 0x40, CVPixelBufferGetBytesPerRow(pb) * (size_t)height);
    CVPixelBufferUnlockBaseAddress(pb, 0);

    // Create LPCM format description.
    AudioStreamBasicDescription asbd = {0};
    asbd.mSampleRate = sampleRate;
    asbd.mFormatID = kAudioFormatLinearPCM;
    asbd.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    asbd.mBitsPerChannel = 16;
    asbd.mChannelsPerFrame = 1;
    asbd.mBytesPerFrame = 2;
    asbd.mFramesPerPacket = 1;
    asbd.mBytesPerPacket = 2;
    CMAudioFormatDescriptionRef fmt = NULL;
    CMAudioFormatDescriptionCreate(NULL, &asbd, 0, NULL, 0, NULL, NULL, &fmt);

    const CMTimeScale srScale = (CMTimeScale)llround(sampleRate);
    const CMTime baseHost = CMTimeMakeWithSeconds(100.0, 60000);
    const double seg1Sec = 1.0;
    const double pauseSec = 0.6;
    const double seg2Sec = 1.0;
    const int framesPerAudioBuf = 1024;
    const double bufDurSec = (double)framesPerAudioBuf / sampleRate;

    // Per-sample duration for LPCM CMSampleBufferCreateReady (1 sample = 1 / sampleRate).
    CMSampleBufferRef (^makeAudioBuf)(double hostSec, int idx) = ^CMSampleBufferRef(double hostSec, int idx) {
        size_t byteLen = (size_t)framesPerAudioBuf * 2;
        CMBlockBufferRef block = NULL;
        CMBlockBufferCreateWithMemoryBlock(NULL, NULL, byteLen, NULL, NULL, 0, byteLen, kCMBlockBufferAssureMemoryNowFlag, &block);
        int16_t *pcm = calloc((size_t)framesPerAudioBuf, sizeof(int16_t));
        for (int s = 0; s < framesPerAudioBuf; s++) {
            double t = ((double)idx * framesPerAudioBuf + s) / sampleRate;
            pcm[s] = (int16_t)(sin(2.0 * M_PI * 440.0 * t) * 8000.0);
        }
        CMBlockBufferReplaceDataBytes(pcm, block, 0, byteLen);
        free(pcm);

        CMSampleTimingInfo ti;
        ti.duration = CMTimeMake(1, srScale);
        ti.presentationTimeStamp = CMTimeMakeWithSeconds(hostSec, srScale);
        ti.decodeTimeStamp = kCMTimeInvalid;
        size_t sampleSize = 2;
        CMSampleBufferRef sb = NULL;
        CMSampleBufferCreateReady(NULL, block, fmt, framesPerAudioBuf, 1, &ti, 1, &sampleSize, &sb);
        CFRelease(block);
        return sb;
    };

    // Interleave video and audio in time order (since expectsMediaDataInRealTime = NO requires interleaving).
    BOOL (^waitReady)(AVAssetWriterInput *) = ^BOOL(AVAssetWriterInput *inp) {
        for (int tries = 0; tries < 500; tries++) {
            if (writer.status != AVAssetWriterStatusWriting) return NO;
            if (inp.isReadyForMoreMediaData) return YES;
            usleep(2000);
        }
        return NO;
    };

    const double jitterPattern[] = { -0.0020, 0.0018, -0.0015, 0.0020, -0.0019, 0.0007, -0.0012, 0.0016 };
    NSInteger appended = 0, expected = 0;
    int bufIdx = 0;

    // Segment 1: 0.0 -> 1.0s interleaved
    int seg1Frames = (int)(seg1Sec * fps);
    int vIdx1 = 0;
    double aTime1 = -0.002;
    while (vIdx1 < seg1Frames || aTime1 < seg1Sec - bufDurSec * 0.5) {
        double nextV = (vIdx1 < seg1Frames) ? (double)vIdx1 / fps : 1e9;
        double nextA = (aTime1 < seg1Sec - bufDurSec * 0.5) ? aTime1 : 1e9;
        if (vIdx1 == 0 || nextV <= nextA) {
            if (!waitReady(vIn)) break;
            [rec appendFrame:pb hostTime:CMTimeAdd(baseHost, CMTimeMakeWithSeconds(nextV, 60000))];
            vIdx1++;
        } else {
            double jitter = jitterPattern[bufIdx % 8];
            double hostSec = 100.0 + aTime1 + (bufIdx == 0 ? 0.0 : jitter);
            CMSampleBufferRef sb = makeAudioBuf(hostSec, bufIdx++);
            if (!waitReady(aIn)) { CFRelease(sb); break; }
            if ([rec appendAudio:sb hostTime:CMTimeMakeWithSeconds(hostSec, 60000) to:aIn last:&rec->_lastMicTime]) {
                appended++;
            }
            expected++;
            CFRelease(sb);
            aTime1 += bufDurSec;
        }
    }

    // Simulate pause at t = 1.0s for 0.6s
    rec->_pausedTotal = CMTimeAdd(rec->_pausedTotal, CMTimeMakeWithSeconds(pauseSec, 60000));
    rec->_resumeHostTime = CMTimeMakeWithSeconds(100.0 + seg1Sec + pauseSec, 60000);

    // One stale pre-resume audio buffer must be rejected without counting as dropped.
    CMSampleBufferRef stale = makeAudioBuf(100.0 + seg1Sec + pauseSec - 0.05, bufIdx);
    if (waitReady(aIn)) {
        BOOL staleAppended = [rec appendAudio:stale hostTime:CMTimeMakeWithSeconds(100.0 + seg1Sec + pauseSec - 0.05, 60000)
                                           to:aIn last:&rec->_lastMicTime];
        if (staleAppended) {
            appended++;
        }
    }
    CFRelease(stale);

    // Segment 2: 1.0 -> 2.0s interleaved (host time 101.6 -> 102.6)
    int seg2Frames = (int)(seg2Sec * fps);
    int vIdx2 = 0;
    double aTime2 = 0.0;
    while (vIdx2 < seg2Frames || aTime2 < seg2Sec - bufDurSec * 0.5) {
        double nextV = (vIdx2 < seg2Frames) ? (double)vIdx2 / fps : 1e9;
        double nextA = (aTime2 < seg2Sec - bufDurSec * 0.5) ? aTime2 : 1e9;
        if (nextV <= nextA) {
            if (!waitReady(vIn)) break;
            double hostSec = 100.0 + seg1Sec + pauseSec + nextV;
            [rec appendFrame:pb hostTime:CMTimeMakeWithSeconds(hostSec, 60000)];
            vIdx2++;
        } else {
            double jitter = jitterPattern[bufIdx % 8];
            double hostSec = 100.0 + seg1Sec + pauseSec + aTime2 + (aTime2 == 0.0 ? 0.0 : jitter);
            CMSampleBufferRef sb = makeAudioBuf(hostSec, bufIdx++);
            if (!waitReady(aIn)) { CFRelease(sb); break; }
            if ([rec appendAudio:sb hostTime:CMTimeMakeWithSeconds(hostSec, 60000) to:aIn last:&rec->_lastMicTime]) {
                appended++;
            }
            expected++;
            CFRelease(sb);
            aTime2 += bufDurSec;
        }
    }

    // Final video frame marking end of 2.0s recording.
    double endHostSec = 100.0 + seg1Sec + pauseSec + seg2Sec;
    if (waitReady(vIn)) {
        [rec appendFrame:pb hostTime:CMTimeMakeWithSeconds(endHostSec, 60000)];
    }

    [vIn markAsFinished];
    [aIn markAsFinished];
    [writer endSessionAtSourceTime:CMTimeMakeWithSeconds(seg1Sec + seg2Sec, 60000)];

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));

    if (fmt != NULL) CFRelease(fmt);
    if (pb != NULL) CVPixelBufferRelease(pb);
    [rec releaseWriter];

    if (outAppended) *outAppended = appended;
    if (outExpected) *outExpected = expected;
    if (writer.status != AVAssetWriterStatusCompleted) {
        if (error) *error = writer.error ?: RecorderError(191, @"Synthetic writer failed.");
        return nil;
    }
    return outURL;
}

@end
