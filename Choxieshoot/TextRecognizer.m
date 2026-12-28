#import "TextRecognizer.h"
#import <Vision/Vision.h>
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <malloc/malloc.h>

static NSTask *gActiveOCRTask = nil;
static BOOL gOCRTaskCancelled = NO;

@implementation CSTextWord

- (instancetype)initWithText:(NSString *)text boundingBox:(NSRect)boundingBox {
    if ((self = [super init])) {
        _text = [text copy];
        _boundingBox = boundingBox;
    }
    return self;
}

- (NSRect)rectInBounds:(NSRect)bounds {
    CGFloat x = NSMinX(bounds) + self.boundingBox.origin.x * NSWidth(bounds);
    CGFloat y = NSMinY(bounds) + self.boundingBox.origin.y * NSHeight(bounds);
    CGFloat w = self.boundingBox.size.width * NSWidth(bounds);
    CGFloat h = self.boundingBox.size.height * NSHeight(bounds);
    return NSInsetRect(NSMakeRect(x, y, w, h), -2.0, -1.5);
}

@end

@implementation CSTextObservation

- (instancetype)initWithText:(NSString *)text
                 boundingBox:(NSRect)boundingBox
                  confidence:(float)confidence
                   lineIndex:(NSInteger)lineIndex {
    return [self initWithText:text boundingBox:boundingBox confidence:confidence lineIndex:lineIndex words:@[]];
}

- (instancetype)initWithText:(NSString *)text
                 boundingBox:(NSRect)boundingBox
                  confidence:(float)confidence
                   lineIndex:(NSInteger)lineIndex
                       words:(NSArray<CSTextWord *> *)words {
    if ((self = [super init])) {
        _text = [text copy];
        _boundingBox = boundingBox;
        _confidence = confidence;
        _lineIndex = lineIndex;
        _words = [words copy] ?: @[];
    }
    return self;
}

- (NSRect)rectInBounds:(NSRect)bounds {
    CGFloat x = NSMinX(bounds) + self.boundingBox.origin.x * NSWidth(bounds);
    CGFloat y = NSMinY(bounds) + self.boundingBox.origin.y * NSHeight(bounds);
    CGFloat w = self.boundingBox.size.width * NSWidth(bounds);
    CGFloat h = self.boundingBox.size.height * NSHeight(bounds);
    return NSInsetRect(NSMakeRect(x, y, w, h), -3.0, -2.0);
}

@end

@implementation CSBarcodeObservation

- (instancetype)initWithPayload:(NSString *)payload
                      symbology:(NSString *)symbology
                    boundingBox:(NSRect)boundingBox {
    if ((self = [super init])) {
        _payload = [payload copy];
        _symbology = [symbology copy];
        _boundingBox = boundingBox;
    }
    return self;
}

- (BOOL)isURL {
    NSString *trimmed = [self.payload stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        return NO;
    }
    NSURL *url = [NSURL URLWithString:trimmed];
    NSString *scheme = url.scheme.lowercaseString;
    return [scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"] || [scheme isEqualToString:@"mailto"];
}

- (NSRect)rectInBounds:(NSRect)bounds {
    CGFloat x = NSMinX(bounds) + self.boundingBox.origin.x * NSWidth(bounds);
    CGFloat y = NSMinY(bounds) + self.boundingBox.origin.y * NSHeight(bounds);
    CGFloat w = self.boundingBox.size.width * NSWidth(bounds);
    CGFloat h = self.boundingBox.size.height * NSHeight(bounds);
    return NSInsetRect(NSMakeRect(x, y, w, h), -4.0, -4.0);
}

@end

@implementation CSTextRecognitionResult

- (instancetype)initWithObservations:(NSArray<CSTextObservation *> *)observations
                            fullText:(NSString *)fullText {
    return [self initWithObservations:observations fullText:fullText barcodes:@[]];
}

- (instancetype)initWithObservations:(NSArray<CSTextObservation *> *)observations
                            fullText:(NSString *)fullText
                            barcodes:(NSArray<CSBarcodeObservation *> *)barcodes {
    if ((self = [super init])) {
        _observations = [observations copy] ?: @[];
        _fullText = [fullText copy] ?: @"";
        _barcodes = [barcodes copy] ?: @[];
    }
    return self;
}

- (NSString *)textForObservationIndexes:(NSIndexSet *)indexes {
    if (indexes.count == 0 || self.observations.count == 0) {
        return @"";
    }
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSMutableArray<NSString *> *currentLineParts = [NSMutableArray array];
    __block NSInteger currentLineIndex = -1;

    [indexes enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL * _Nonnull stop) {
        if (idx >= self.observations.count) {
            return;
        }
        CSTextObservation *obs = self.observations[idx];
        if (obs.text.length == 0) {
            return;
        }
        if (currentLineIndex >= 0 && obs.lineIndex != currentLineIndex) {
            if (currentLineParts.count > 0) {
                [lines addObject:[currentLineParts componentsJoinedByString:@"  "]];
                [currentLineParts removeAllObjects];
            }
        }
        currentLineIndex = obs.lineIndex;
        [currentLineParts addObject:obs.text];
    }];

    if (currentLineParts.count > 0) {
        [lines addObject:[currentLineParts componentsJoinedByString:@"  "]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

- (NSArray<NSString *> *)extractItemsForFilter:(CSOCRExtractFilter)filter fromText:(NSString *)text {
    if (text.length == 0 || filter == CSOCRExtractFilterAll) {
        return @[];
    }
    NSMutableArray<NSString *> *results = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    void (^addUnique)(NSString *) = ^(NSString *raw) {
        NSString *item = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        while (item.length > 0 && [@".,;:)>" containsString:[item substringFromIndex:item.length - 1]]) {
            if (filter == CSOCRExtractFilterNumbers && [item hasSuffix:@"."]) break;
            item = [item substringToIndex:item.length - 1];
        }
        if (item.length == 0) return;
        NSString *key = item.lowercaseString;
        if (![seen containsObject:key]) {
            [seen addObject:key];
            [results addObject:item];
        }
    };

    if (filter == CSOCRExtractFilterLinks) {
        NSDataDetector *det = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
        [det enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            NSString *scheme = m.URL.scheme.lowercaseString;
            if (![scheme isEqualToString:@"mailto"]) {
                addUnique([text substringWithRange:m.range]);
            }
        }];
        if (results.count == 0) {
            NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"(?:https?://|www\\.)[^\\s<>\"']+" options:NSRegularExpressionCaseInsensitive error:nil];
            [rx enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
                addUnique([text substringWithRange:m.range]);
            }];
        }
    } else if (filter == CSOCRExtractFilterEmails) {
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}" options:NSRegularExpressionCaseInsensitive error:nil];
        [rx enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            addUnique([text substringWithRange:m.range]);
        }];
    } else if (filter == CSOCRExtractFilterNumbers) {
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"(?:[$€£¥#]\\s?)?\\d+(?:[,.:/-]\\d+)*%?" options:0 error:nil];
        [rx enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            addUnique([text substringWithRange:m.range]);
        }];
    }
    return results;
}

- (NSString *)applyCase:(CSOCRCaseTransform)caseTransform toString:(NSString *)text {
    switch (caseTransform) {
        case CSOCRCaseTransformLowercase: return text.lowercaseString;
        case CSOCRCaseTransformUppercase: return text.uppercaseString;
        case CSOCRCaseTransformTitleCase: return text.capitalizedString;
        case CSOCRCaseTransformOriginal:
        default: return text;
    }
}

- (NSString *)formattedTextForObservationIndexes:(NSIndexSet *)indexes
                                          format:(CSOCRFormatMode)format
                                          filter:(CSOCRExtractFilter)filter
                                   caseTransform:(CSOCRCaseTransform)caseTransform {
    if (indexes.count == 0 || self.observations.count == 0) {
        return @"";
    }
    // Build raw visual lines with Y bounds so Paragraphs mode can detect real vertical breaks.
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSMutableArray<NSNumber *> *lineMinY = [NSMutableArray array];
    NSMutableArray<NSNumber *> *lineHeights = [NSMutableArray array];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    __block NSInteger curLine = -1;
    __block CGFloat curMinY = 1.0, curMaxY = 0.0;

    void (^flushLine)(void) = ^{
        if (parts.count > 0) {
            [lines addObject:[parts componentsJoinedByString:@" "]];
            [lineMinY addObject:@(curMinY)];
            [lineHeights addObject:@(MAX(0.01, curMaxY - curMinY))];
            [parts removeAllObjects];
            curMinY = 1.0;
            curMaxY = 0.0;
        }
    };

    [indexes enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
        if (idx >= self.observations.count) return;
        CSTextObservation *obs = self.observations[idx];
        if (obs.text.length == 0) return;
        if (curLine >= 0 && obs.lineIndex != curLine) {
            flushLine();
        }
        curLine = obs.lineIndex;
        curMinY = MIN(curMinY, NSMinY(obs.boundingBox));
        curMaxY = MAX(curMaxY, NSMaxY(obs.boundingBox));
        [parts addObject:obs.text];
    }];
    flushLine();

    NSString *joined = [lines componentsJoinedByString:@"\n"];
    if (filter != CSOCRExtractFilterAll) {
        NSArray<NSString *> *extracted = [self extractItemsForFilter:filter fromText:joined];
        NSString *out = [extracted componentsJoinedByString:(format == CSOCRFormatModeSingleLine ? @" " : @"\n")];
        return [self applyCase:caseTransform toString:out];
    }

    NSString *result = joined;
    if (format == CSOCRFormatModeSingleLine) {
        NSArray<NSString *> *tokens = [[joined stringByReplacingOccurrencesOfString:@"\n" withString:@" "]
                                       componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSMutableArray<NSString *> *clean = [NSMutableArray array];
        for (NSString *t in tokens) { if (t.length > 0) [clean addObject:t]; }
        result = [clean componentsJoinedByString:@" "];
    } else if (format == CSOCRFormatModeParagraphs && lines.count > 1) {
        NSArray<NSNumber *> *sortedH = [lineHeights sortedArrayUsingSelector:@selector(compare:)];
        CGFloat medianH = sortedH[sortedH.count / 2].doubleValue;
        NSMutableString *buf = [NSMutableString stringWithString:lines[0]];
        for (NSUInteger i = 1; i < lines.count; i++) {
            CGFloat prevBottom = lineMinY[i - 1].doubleValue;
            CGFloat curTop = lineMinY[i].doubleValue + lineHeights[i].doubleValue;
            CGFloat gap = prevBottom - curTop;
            if (gap > medianH * 0.85) {
                [buf appendString:@"\n\n"];
            } else {
                [buf appendString:@" "];
            }
            [buf appendString:lines[i]];
        }
        result = buf;
    } else if (format == CSOCRFormatModeClean) {
        NSMutableArray<NSString *> *cleanedLines = [NSMutableArray array];
        for (NSString *ln in lines) {
            NSString *s = [ln stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            s = [s stringByReplacingOccurrencesOfString:@"“" withString:@"\""];
            s = [s stringByReplacingOccurrencesOfString:@"”" withString:@"\""];
            s = [s stringByReplacingOccurrencesOfString:@"‘" withString:@"'"];
            s = [s stringByReplacingOccurrencesOfString:@"’" withString:@"'"];
            s = [s stringByReplacingOccurrencesOfString:@"—" withString:@"-"];
            s = [s stringByReplacingOccurrencesOfString:@"–" withString:@"-"];
            // Strip stray OCR leading bullet glyphs.
            while (s.length > 1 && [@"•·▪︎◦|¦" containsString:[s substringToIndex:1]]) {
                s = [[s substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            }
            NSRegularExpression *sp = [NSRegularExpression regularExpressionWithPattern:@" {2,}" options:0 error:nil];
            s = [sp stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
            if (s.length > 0) [cleanedLines addObject:s];
        }
        result = [cleanedLines componentsJoinedByString:@"\n"];
    }
    return [self applyCase:caseTransform toString:result];
}

- (NSIndexSet *)observationIndexesMatchingQuery:(nullable NSString *)query
                                         filter:(CSOCRExtractFilter)filter {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableIndexSet *matches = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < self.observations.count; i++) {
        NSString *txt = self.observations[i].text ?: @"";
        BOOL ok = YES;
        if (trimmed.length > 0) {
            ok = ([txt rangeOfString:trimmed options:NSCaseInsensitiveSearch].location != NSNotFound);
        }
        if (ok && filter != CSOCRExtractFilterAll) {
            ok = ([self extractItemsForFilter:filter fromText:txt].count > 0);
        }
        if (ok) [matches addIndex:i];
    }
    return matches;
}

- (NSUInteger)countForExtractFilter:(CSOCRExtractFilter)filter
                            indexes:(NSIndexSet *)indexes {
    if (filter == CSOCRExtractFilterAll || indexes.count == 0) {
        return 0;
    }
    NSString *text = [self textForObservationIndexes:indexes];
    return [self extractItemsForFilter:filter fromText:text].count;
}

@end

@implementation TextRecognizer

+ (void)cancelActiveRecognition {
    @synchronized (self) {
        gOCRTaskCancelled = YES;
        if (gActiveOCRTask != nil) {
            @try {
                if (gActiveOCRTask.isRunning) {
                    [gActiveOCRTask terminate];
                }
            } @catch (NSException *e) {}
            gActiveOCRTask = nil;
        }
    }
}

+ (void)recognizeQuickTextInImage:(NSImage *)image
                       completion:(void (^)(CSTextRecognitionResult * _Nullable, NSError * _Nullable))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        CSTextRecognitionResult *result = nil;
        NSError *error = nil;
        @autoreleasepool {
            result = [self recognizeObservationsInImageSync:image fastPath:YES error:&error];
        }
        malloc_zone_pressure_relief(NULL, 0);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(result, error);
        });
    });
}

+ (void)recognizeObservationsInImage:(NSImage *)image
                          completion:(void (^)(CSTextRecognitionResult * _Nullable, NSError * _Nullable))completion {
    @synchronized (self) {
        gOCRTaskCancelled = NO;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __block CSTextRecognitionResult *result = nil;
        __block NSError *error = nil;
        @autoreleasepool {
            result = [self recognizeObservationsViaWorkerWithImage:image error:&error];
            BOOL wasCancelled = NO;
            @synchronized (self) {
                wasCancelled = gOCRTaskCancelled;
            }
            if (result == nil && wasCancelled) {
                error = [NSError errorWithDomain:@"ChoxieshootTextRecognizer"
                                            code:NSUserCancelledError
                                        userInfo:@{NSLocalizedDescriptionKey: @"Text recognition was cancelled."}];
            } else if (result == nil) {
                // Always fall back in-process if the short-lived worker failed so Text capture never dies silently.
                error = nil;
                result = [self recognizeObservationsInImageSync:image fastPath:NO error:&error];
            }
        }
        malloc_zone_pressure_relief(NULL, 0);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(result, error);
        });
    });
}

+ (nullable CSTextRecognitionResult *)recognizeObservationsViaWorkerWithImage:(NSImage *)image
                                                                        error:(NSError **)error {
    if (image == nil) {
        return nil;
    }
    NSString *execPath = [[NSBundle mainBundle] executablePath];
    if (execPath.length == 0 || ![[NSFileManager defaultManager] isExecutableFileAtPath:execPath]) {
        return nil;
    }

    CGImageRef cgImage = [image CGImageForProposedRect:NULL context:NULL hints:NULL];
    if (cgImage == NULL) {
        return nil;
    }

    NSString *tempName = [NSString stringWithFormat:@"choxieshoot-ocr-%@.tiff", [NSUUID UUID].UUIDString];
    NSString *tempPath = [NSTemporaryDirectory() stringByAppendingPathComponent:tempName];
    NSURL *tempURL = [NSURL fileURLWithPath:tempPath];
    @autoreleasepool {
        CFStringRef tiffType = (__bridge CFStringRef)UTTypeTIFF.identifier;
        CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)tempURL, tiffType, 1, NULL);
        if (dest == NULL) {
            return nil;
        }
        // Uncompressed TIFF avoids slow zlib encode/decode when handing frames to the short-lived worker.
        CGImageDestinationAddImage(dest, cgImage, (__bridge CFDictionaryRef)@{
            (id)kCGImagePropertyTIFFDictionary: @{(id)kCGImagePropertyTIFFCompression: @(1)}
        });
        BOOL finalized = CGImageDestinationFinalize(dest);
        CFRelease(dest);
        if (!finalized) {
            [[NSFileManager defaultManager] removeItemAtPath:tempPath error:NULL];
            return nil;
        }
    }

    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:execPath];
    task.arguments = @[@"--ocr-worker", tempPath];
    NSPipe *outPipe = [NSPipe pipe];
    task.standardOutput = outPipe;
    task.standardError = [NSFileHandle fileHandleWithNullDevice];

    @synchronized (self) {
        if (gOCRTaskCancelled) {
            [[NSFileManager defaultManager] removeItemAtPath:tempPath error:NULL];
            return nil;
        }
        gActiveOCRTask = task;
    }

    NSError *launchError = nil;
    if (![task launchAndReturnError:&launchError]) {
        @synchronized (self) {
            if (gActiveOCRTask == task) {
                gActiveOCRTask = nil;
            }
        }
        [[NSFileManager defaultManager] removeItemAtPath:tempPath error:NULL];
        return nil;
    }

    dispatch_semaphore_t sema = dispatch_semaphore_create(0);
    __block NSData *outData = nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        outData = [[outPipe fileHandleForReading] readDataToEndOfFile];
        [task waitUntilExit];
        dispatch_semaphore_signal(sema);
    });

    intptr_t timedOut = dispatch_semaphore_wait(sema, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)));
    @synchronized (self) {
        if (gActiveOCRTask == task) {
            gActiveOCRTask = nil;
        }
    }
    [[NSFileManager defaultManager] removeItemAtPath:tempPath error:NULL];

    if (timedOut != 0) {
        fprintf(stderr, "[TextRecognizer] Worker timed out after 8s, terminating task...\n");
        @try {
            [task terminate];
        } @catch (NSException *e) {}
        return nil;
    }

    if (task.terminationStatus != 0 || outData.length == 0) {
        return nil;
    }

    NSDictionary *dict = [NSPropertyListSerialization propertyListWithData:outData
                                                                   options:NSPropertyListImmutable
                                                                    format:NULL
                                                                     error:NULL];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSArray<NSDictionary *> *rawObs = dict[@"observations"];
    NSMutableArray<CSTextObservation *> *observations = [NSMutableArray arrayWithCapacity:rawObs.count];
    for (NSDictionary *o in rawObs) {
        NSString *text = o[@"text"] ?: @"";
        NSRect box = NSMakeRect([o[@"x"] doubleValue],
                                [o[@"y"] doubleValue],
                                [o[@"w"] doubleValue],
                                [o[@"h"] doubleValue]);
        float conf = [o[@"c"] floatValue];
        NSInteger lineIdx = [o[@"l"] integerValue];
        [observations addObject:[[CSTextObservation alloc] initWithText:text
                                                            boundingBox:box
                                                             confidence:conf
                                                              lineIndex:lineIdx]];
    }

    NSArray<NSDictionary *> *rawBarcodes = dict[@"barcodes"];
    NSMutableArray<CSBarcodeObservation *> *barcodes = [NSMutableArray arrayWithCapacity:rawBarcodes.count];
    for (NSDictionary *b in rawBarcodes) {
        NSString *payload = b[@"payload"] ?: @"";
        NSString *sym = b[@"symbology"] ?: @"QR";
        NSRect box = NSMakeRect([b[@"x"] doubleValue],
                                [b[@"y"] doubleValue],
                                [b[@"w"] doubleValue],
                                [b[@"h"] doubleValue]);
        [barcodes addObject:[[CSBarcodeObservation alloc] initWithPayload:payload
                                                                symbology:sym
                                                              boundingBox:box]];
    }

    NSString *fullText = dict[@"fullText"] ?: @"";
    return [[CSTextRecognitionResult alloc] initWithObservations:observations
                                                        fullText:fullText
                                                        barcodes:barcodes];
}

+ (int)runOCRWorkerWithImagePath:(NSString *)imagePath {
    @autoreleasepool {
        if (imagePath.length == 0) {
            return 2;
        }
        NSImage *image = [[NSImage alloc] initWithContentsOfFile:imagePath];
        if (image == nil) {
            return 3;
        }
        NSError *error = nil;
        CSTextRecognitionResult *result = [self recognizeObservationsInImageSync:image error:&error];
        if (result == nil) {
            return 4;
        }
        NSMutableArray<NSDictionary *> *rawObs = [NSMutableArray arrayWithCapacity:result.observations.count];
        for (CSTextObservation *o in result.observations) {
            [rawObs addObject:@{
                @"text": o.text ?: @"",
                @"x": @(o.boundingBox.origin.x),
                @"y": @(o.boundingBox.origin.y),
                @"w": @(o.boundingBox.size.width),
                @"h": @(o.boundingBox.size.height),
                @"c": @(o.confidence),
                @"l": @(o.lineIndex)
            }];
        }
        NSMutableArray<NSDictionary *> *rawBarcodes = [NSMutableArray arrayWithCapacity:result.barcodes.count];
        for (CSBarcodeObservation *b in result.barcodes) {
            [rawBarcodes addObject:@{
                @"payload": b.payload ?: @"",
                @"symbology": b.symbology ?: @"QR",
                @"x": @(b.boundingBox.origin.x),
                @"y": @(b.boundingBox.origin.y),
                @"w": @(b.boundingBox.size.width),
                @"h": @(b.boundingBox.size.height)
            }];
        }
        NSDictionary *payload = @{
            @"fullText": result.fullText ?: @"",
            @"observations": rawObs,
            @"barcodes": rawBarcodes
        };
        NSData *plistData = [NSPropertyListSerialization dataWithPropertyList:payload
                                                                       format:NSPropertyListBinaryFormat_v1_0
                                                                      options:0
                                                                        error:NULL];
        if (plistData.length == 0) {
            return 5;
        }
        [[NSFileHandle fileHandleWithStandardOutput] writeData:plistData];
        return 0;
    }
}

+ (CSTextRecognitionResult *)recognizeObservationsInImageSync:(NSImage *)image error:(NSError **)error {
    return [self recognizeObservationsInImageSync:image fastPath:NO error:error];
}

+ (CSTextRecognitionResult *)recognizeObservationsInImageSync:(NSImage *)image fastPath:(BOOL)fastPath error:(NSError **)error {
    if (image == nil) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"ChoxieshootTextRecognizer"
                                         code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"No image to recognise."}];
        }
        return nil;
    }

    __block CSTextRecognitionResult *finalResult = nil;
    __block NSError *capturedError = nil;
    @autoreleasepool {
        CGImageRef cgImage = [image CGImageForProposedRect:NULL context:NULL hints:NULL];
        if (cgImage == NULL) {
            capturedError = [NSError errorWithDomain:@"ChoxieshootTextRecognizer"
                                                code:2
                                            userInfo:@{NSLocalizedDescriptionKey: @"The screenshot could not be converted for recognition."}];
        } else {
            CGImageRef ocrImage = cgImage;
            BOOL ownsOCRImage = NO;
            BOOL needsPadRemap = NO;
            CGFloat padNormX = 0.0, padNormY = 0.0;
            CGFloat contentNormW = 1.0, contentNormH = 1.0;
            size_t srcW = CGImageGetWidth(cgImage);
            size_t srcH = CGImageGetHeight(cgImage);
            size_t maxDim = MAX(srcW, srcH);
            if (maxDim > 1800) {
                // Downscale huge Retina captures uniformly to max 1600px longest edge:
                // 2.5–4x faster Vision pass with much lower GPU/ANE memory; [0,1] coords stay exact.
                CGFloat scale = 1600.0 / (CGFloat)maxDim;
                size_t dstW = MAX(1, (size_t)llround((CGFloat)srcW * scale));
                size_t dstH = MAX(1, (size_t)llround((CGFloat)srcH * scale));
                CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                CGContextRef ctx = CGBitmapContextCreate(NULL, dstW, dstH, 8, 0, cs,
                                                         kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
                CGColorSpaceRelease(cs);
                if (ctx != NULL) {
                    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
                    CGContextDrawImage(ctx, CGRectMake(0, 0, dstW, dstH), cgImage);
                    CGImageRef scaled = CGBitmapContextCreateImage(ctx);
                    CGContextRelease(ctx);
                    if (scaled != NULL) {
                        ocrImage = scaled;
                        ownsOCRImage = YES;
                    }
                }
            } else if (srcW > 0 && srcH > 0 && (srcW < 240 || srcH < 100)) {
                // Tight single-line or small crops often miss Vision's text detector; upscale and add neutral margin.
                CGFloat scale = (srcH < 48) ? 3.0 : 2.0;
                CGFloat pad = 24.0;
                size_t dstW = (size_t)ceil((CGFloat)srcW * scale + pad * 2.0);
                size_t dstH = (size_t)ceil((CGFloat)srcH * scale + pad * 2.0);
                CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                CGContextRef ctx = CGBitmapContextCreate(NULL, dstW, dstH, 8, 0, cs,
                                                         kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
                CGColorSpaceRelease(cs);
                if (ctx != NULL) {
                    CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
                    CGContextFillRect(ctx, CGRectMake(0, 0, dstW, dstH));
                    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
                    CGContextDrawImage(ctx, CGRectMake(pad, pad, (CGFloat)srcW * scale, (CGFloat)srcH * scale), cgImage);
                    CGImageRef padded = CGBitmapContextCreateImage(ctx);
                    CGContextRelease(ctx);
                    if (padded != NULL) {
                        ocrImage = padded;
                        ownsOCRImage = YES;
                        needsPadRemap = YES;
                        padNormX = pad / (CGFloat)dstW;
                        padNormY = pad / (CGFloat)dstH;
                        contentNormW = ((CGFloat)srcW * scale) / (CGFloat)dstW;
                        contentNormH = ((CGFloat)srcH * scale) / (CGFloat)dstH;
                    }
                }
            }

            VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:ocrImage options:@{}];
            VNRecognizeTextRequest *textRequest = [[VNRecognizeTextRequest alloc] init];
            textRequest.recognitionLevel = fastPath ? VNRequestTextRecognitionLevelFast : VNRequestTextRecognitionLevelAccurate;
            textRequest.usesLanguageCorrection = YES;
            if (!fastPath) {
                if (@available(macOS 13.0, *)) {
                    textRequest.automaticallyDetectsLanguage = YES;
                }
            }

            VNDetectBarcodesRequest *barcodeRequest = [[VNDetectBarcodesRequest alloc] init];
            barcodeRequest.symbologies = fastPath
                ? @[VNBarcodeSymbologyQR]
                : @[
                    VNBarcodeSymbologyQR,
                    VNBarcodeSymbologyAztec,
                    VNBarcodeSymbologyDataMatrix,
                    VNBarcodeSymbologyCode128,
                    VNBarcodeSymbologyEAN13
                ];

            NSError *performError = nil;
            BOOL bothOK = [handler performRequests:@[textRequest, barcodeRequest] error:&performError];
            if (!bothOK) {
                // Retry text recognition alone if combined request failed on barcode request
                performError = nil;
                if (![handler performRequests:@[textRequest] error:&performError]) {
                    capturedError = performError;
                }
            }

            // If fastPath found nothing at all (e.g. stylized/faint text), automatically fall back to Accurate.
            if (fastPath && capturedError == nil && textRequest.results.count == 0 && barcodeRequest.results.count == 0) {
                VNRecognizeTextRequest *accurateReq = [[VNRecognizeTextRequest alloc] init];
                accurateReq.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
                accurateReq.usesLanguageCorrection = YES;
                if ([handler performRequests:@[accurateReq] error:NULL]) {
                    textRequest = accurateReq;
                }
            }

            if (capturedError == nil) {
                NSArray<CSBarcodeObservation *> *barcodes = [self barcodesFromRequest:barcodeRequest
                                                                          requestSucceeded:bothOK
                                                                                   cgImage:ocrImage];
                NSArray<VNRecognizedTextObservation *> *results = textRequest.results ?: @[];
                finalResult = [self resultFromObservations:results barcodes:barcodes];
                if (needsPadRemap && finalResult != nil && contentNormW > 0.0 && contentNormH > 0.0) {
                    NSRect (^remapBox)(NSRect) = ^NSRect(NSRect b) {
                        CGFloat rx = MAX(0.0, MIN(1.0, (b.origin.x - padNormX) / contentNormW));
                        CGFloat ry = MAX(0.0, MIN(1.0, (b.origin.y - padNormY) / contentNormH));
                        CGFloat rw = MAX(0.0, MIN(1.0 - rx, b.size.width / contentNormW));
                        CGFloat rh = MAX(0.0, MIN(1.0 - ry, b.size.height / contentNormH));
                        return NSMakeRect(rx, ry, rw, rh);
                    };
                    NSMutableArray<CSTextObservation *> *mappedObs = [NSMutableArray arrayWithCapacity:finalResult.observations.count];
                    for (CSTextObservation *o in finalResult.observations) {
                        NSMutableArray<CSTextWord *> *mappedWords = [NSMutableArray arrayWithCapacity:o.words.count];
                        for (CSTextWord *wd in o.words) {
                            [mappedWords addObject:[[CSTextWord alloc] initWithText:wd.text boundingBox:remapBox(wd.boundingBox)]];
                        }
                        [mappedObs addObject:[[CSTextObservation alloc] initWithText:o.text
                                                                         boundingBox:remapBox(o.boundingBox)
                                                                          confidence:o.confidence
                                                                           lineIndex:o.lineIndex
                                                                               words:mappedWords]];
                    }
                    NSMutableArray<CSBarcodeObservation *> *mappedBarcodes = [NSMutableArray arrayWithCapacity:finalResult.barcodes.count];
                    for (CSBarcodeObservation *bc in finalResult.barcodes) {
                        [mappedBarcodes addObject:[[CSBarcodeObservation alloc] initWithPayload:bc.payload
                                                                                      symbology:bc.symbology
                                                                                    boundingBox:remapBox(bc.boundingBox)]];
                    }
                    finalResult = [[CSTextRecognitionResult alloc] initWithObservations:mappedObs
                                                                               fullText:finalResult.fullText
                                                                               barcodes:mappedBarcodes];
                }
            }
            if (ownsOCRImage) {
                CGImageRelease(ocrImage);
            }
        }
    }
    if (finalResult == nil && error != NULL) {
        *error = capturedError;
    }
    return finalResult;
}

+ (NSArray<CSBarcodeObservation *> *)barcodesFromRequest:(VNDetectBarcodesRequest *)barcodeRequest
                                        requestSucceeded:(BOOL)requestSucceeded
                                                 cgImage:(CGImageRef)cgImage {
    if (cgImage == NULL) {
        return @[];
    }
    NSMutableArray<CSBarcodeObservation *> *barcodes = [NSMutableArray array];
    NSMutableSet<NSString *> *seenPayloads = [NSMutableSet set];

    if (requestSucceeded) {
        for (VNBarcodeObservation *obs in barcodeRequest.results) {
            NSString *payload = [obs.payloadStringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (payload.length > 0 && ![seenPayloads containsObject:payload]) {
                [seenPayloads addObject:payload];
                NSString *sym = obs.symbology ?: @"QR";
                if ([sym containsString:@"QR"]) {
                    sym = @"QR";
                } else if ([sym hasPrefix:@"VNBarcodeSymbology"]) {
                    sym = [sym substringFromIndex:@"VNBarcodeSymbology".length];
                }
                CSBarcodeObservation *item = [[CSBarcodeObservation alloc] initWithPayload:payload
                                                                                 symbology:sym
                                                                               boundingBox:NSRectFromCGRect(obs.boundingBox)];
                [barcodes addObject:item];
            }
        }
    }

    // Only fall back to CoreImage QR detection when Vision's barcode request failed, avoiding a slow CPU scan on every text capture.
    if (!requestSucceeded) {
        @autoreleasepool {
            CIImage *ciImage = [CIImage imageWithCGImage:cgImage];
            CIContext *ciContext = [CIContext contextWithOptions:nil];
            CIDetector *qrDetector = [CIDetector detectorOfType:CIDetectorTypeQRCode
                                                        context:ciContext
                                                        options:@{CIDetectorAccuracy: CIDetectorAccuracyHigh}];
            NSArray<CIFeature *> *features = [qrDetector featuresInImage:ciImage];
            CGFloat imgW = MAX((CGFloat)CGImageGetWidth(cgImage), 1.0);
            CGFloat imgH = MAX((CGFloat)CGImageGetHeight(cgImage), 1.0);
            for (CIFeature *feature in features) {
                if ([feature isKindOfClass:[CIQRCodeFeature class]]) {
                    CIQRCodeFeature *qr = (CIQRCodeFeature *)feature;
                    NSString *payload = [qr.messageString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (payload.length > 0 && ![seenPayloads containsObject:payload]) {
                        [seenPayloads addObject:payload];
                        CGRect b = qr.bounds;
                        NSRect norm = NSMakeRect(b.origin.x / imgW,
                                                 b.origin.y / imgH,
                                                 b.size.width / imgW,
                                                 b.size.height / imgH);
                        CSBarcodeObservation *item = [[CSBarcodeObservation alloc] initWithPayload:payload
                                                                                         symbology:@"QR"
                                                                                       boundingBox:norm];
                        [barcodes addObject:item];
                    }
                }
            }
        }
    }

    return barcodes;
}

+ (void)recognizeTextInImage:(NSImage *)image
                  completion:(void (^)(NSString * _Nullable, NSError * _Nullable))completion {
    [self recognizeObservationsInImage:image completion:^(CSTextRecognitionResult * _Nullable result, NSError * _Nullable error) {
        completion(result.fullText, error);
    }];
}

+ (NSString *)recognizeTextInImageSync:(NSImage *)image error:(NSError **)error {
    CSTextRecognitionResult *result = [self recognizeObservationsInImageSync:image error:error];
    return result.fullText;
}

+ (CSTextRecognitionResult *)resultFromObservations:(NSArray<VNRecognizedTextObservation *> *)observations
                                           barcodes:(NSArray<CSBarcodeObservation *> *)barcodes {
    // Vision returns observations in no guaranteed reading order. Group them
    // into visual lines (bands with strong vertical overlap), order the bands
    // top-to-bottom, then each line left-to-right. Bounding boxes are
    // normalised with a bottom-left origin.
    NSMutableArray<NSMutableArray<VNRecognizedTextObservation *> *> *bands = [NSMutableArray array];

    for (VNRecognizedTextObservation *observation in observations) {
        CGRect box = observation.boundingBox;
        NSInteger matchingBand = -1;
        for (NSInteger i = 0; i < (NSInteger)bands.count; i++) {
            NSMutableArray<VNRecognizedTextObservation *> *band = bands[i];
            for (VNRecognizedTextObservation *member in band) {
                CGRect memberBox = member.boundingBox;
                CGFloat overlap = MIN(NSMaxY(box), NSMaxY(memberBox)) - MAX(NSMinY(box), NSMinY(memberBox));
                CGFloat minHeight = MIN(box.size.height, memberBox.size.height);
                if (minHeight > 0 && overlap / minHeight > 0.5) {
                    matchingBand = i;
                    break;
                }
            }
            if (matchingBand >= 0) {
                break;
            }
        }
        if (matchingBand >= 0) {
            [bands[matchingBand] addObject:observation];
        } else {
            [bands addObject:[NSMutableArray arrayWithObject:observation]];
        }
    }

    [bands sortUsingComparator:^NSComparisonResult(NSArray<VNRecognizedTextObservation *> *a,
                                                   NSArray<VNRecognizedTextObservation *> *b) {
        CGFloat topA = 0, topB = 0;
        for (VNRecognizedTextObservation *o in a) { topA = MAX(topA, NSMaxY(o.boundingBox)); }
        for (VNRecognizedTextObservation *o in b) { topB = MAX(topB, NSMaxY(o.boundingBox)); }
        return topA > topB ? NSOrderedAscending : (topA < topB ? NSOrderedDescending : NSOrderedSame);
    }];

    NSMutableArray<CSTextObservation *> *orderedObservations = [NSMutableArray array];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSInteger lineIndex = 0;

    for (NSMutableArray<VNRecognizedTextObservation *> *band in bands) {
        [band sortUsingComparator:^NSComparisonResult(VNRecognizedTextObservation *a,
                                                      VNRecognizedTextObservation *b) {
            return NSMinX(a.boundingBox) < NSMinX(b.boundingBox) ? NSOrderedAscending : NSOrderedDescending;
        }];
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        for (VNRecognizedTextObservation *observation in band) {
            VNRecognizedText *candidate = [observation topCandidates:1].firstObject;
            NSString *raw = candidate.string ?: @"";
            NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length > 0) {
                [parts addObject:trimmed];
                NSMutableArray<CSTextWord *> *words = [NSMutableArray array];
                NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
                NSUInteger len = raw.length;
                NSUInteger pos = 0;
                while (pos < len) {
                    while (pos < len && [ws characterIsMember:[raw characterAtIndex:pos]]) pos++;
                    if (pos >= len) break;
                    NSUInteger start = pos;
                    while (pos < len && ![ws characterIsMember:[raw characterAtIndex:pos]]) pos++;
                    NSRange range = NSMakeRange(start, pos - start);
                    NSString *tok = [raw substringWithRange:range];
                    VNRectangleObservation *wRect = [candidate boundingBoxForRange:range error:NULL];
                    NSRect wordBox = wRect != nil
                        ? NSRectFromCGRect(wRect.boundingBox)
                        : NSRectFromCGRect(observation.boundingBox);
                    [words addObject:[[CSTextWord alloc] initWithText:tok boundingBox:wordBox]];
                }
                CSTextObservation *item = [[CSTextObservation alloc] initWithText:trimmed
                                                                      boundingBox:NSRectFromCGRect(observation.boundingBox)
                                                                       confidence:candidate.confidence
                                                                        lineIndex:lineIndex
                                                                            words:words];
                [orderedObservations addObject:item];
            }
        }
        if (parts.count > 0) {
            [lines addObject:[parts componentsJoinedByString:@"  "]];
            lineIndex++;
        }
    }

    NSString *fullText = [lines componentsJoinedByString:@"\n"];
    return [[CSTextRecognitionResult alloc] initWithObservations:orderedObservations
                                                        fullText:fullText
                                                        barcodes:barcodes];
}

@end
