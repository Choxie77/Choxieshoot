#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// A single recognized word/token inside a line observation.
/// `boundingBox` is normalized in [0, 1] with a bottom-left origin.
@interface CSTextWord : NSObject

@property (nonatomic, copy, readonly) NSString *text;
@property (nonatomic, readonly) NSRect boundingBox;

- (instancetype)initWithText:(NSString *)text boundingBox:(NSRect)boundingBox;
- (NSRect)rectInBounds:(NSRect)bounds;

@end

/// A single recognized text region on the screenshot.
/// `boundingBox` is normalized in [0, 1] with a bottom-left origin (matching AppKit view coordinates).
@interface CSTextObservation : NSObject

@property (nonatomic, copy, readonly) NSString *text;
@property (nonatomic, readonly) NSRect boundingBox;
@property (nonatomic, readonly) float confidence;
@property (nonatomic, readonly) NSInteger lineIndex;
@property (nonatomic, copy, readonly) NSArray<CSTextWord *> *words;

- (instancetype)initWithText:(NSString *)text
                 boundingBox:(NSRect)boundingBox
                  confidence:(float)confidence
                   lineIndex:(NSInteger)lineIndex;

- (instancetype)initWithText:(NSString *)text
                 boundingBox:(NSRect)boundingBox
                  confidence:(float)confidence
                   lineIndex:(NSInteger)lineIndex
                       words:(NSArray<CSTextWord *> *)words;

/// Converts the normalized bounding box into the given view bounds (bottom-left origin).
- (NSRect)rectInBounds:(NSRect)bounds;

@end

/// A single recognized QR code or barcode on the screenshot.
/// `boundingBox` is normalized in [0, 1] with a bottom-left origin.
@interface CSBarcodeObservation : NSObject

@property (nonatomic, copy, readonly) NSString *payload;
@property (nonatomic, copy, readonly) NSString *symbology;
@property (nonatomic, readonly) NSRect boundingBox;
@property (nonatomic, readonly) BOOL isURL;

- (instancetype)initWithPayload:(NSString *)payload
                      symbology:(NSString *)symbology
                    boundingBox:(NSRect)boundingBox;

/// Converts the normalized bounding box into the given view bounds (bottom-left origin).
- (NSRect)rectInBounds:(NSRect)bounds;

@end

/// Structured result of an OCR + barcode pass over a screenshot.
@interface CSTextRecognitionResult : NSObject

@property (nonatomic, copy, readonly) NSArray<CSTextObservation *> *observations;
@property (nonatomic, copy, readonly) NSString *fullText;
@property (nonatomic, copy, readonly) NSArray<CSBarcodeObservation *> *barcodes;

- (instancetype)initWithObservations:(NSArray<CSTextObservation *> *)observations
                            fullText:(NSString *)fullText;

- (instancetype)initWithObservations:(NSArray<CSTextObservation *> *)observations
                            fullText:(NSString *)fullText
                            barcodes:(NSArray<CSBarcodeObservation *> *)barcodes;

typedef NS_ENUM(NSInteger, CSOCRFormatMode) {
    CSOCRFormatModeLines = 0,
    CSOCRFormatModeSingleLine = 1,
    CSOCRFormatModeParagraphs = 2,
    CSOCRFormatModeClean = 3
};

typedef NS_ENUM(NSInteger, CSOCRExtractFilter) {
    CSOCRExtractFilterAll = 0,
    CSOCRExtractFilterLinks = 1,
    CSOCRExtractFilterEmails = 2,
    CSOCRExtractFilterNumbers = 3
};

typedef NS_ENUM(NSInteger, CSOCRCaseTransform) {
    CSOCRCaseTransformOriginal = 0,
    CSOCRCaseTransformLowercase = 1,
    CSOCRCaseTransformUppercase = 2,
    CSOCRCaseTransformTitleCase = 3
};

/// Joins the observations at `indexes` in reading order, preserving line breaks between visual lines.
- (NSString *)textForObservationIndexes:(NSIndexSet *)indexes;

/// Formats, filters (Links/Emails/Numbers), and transforms case for the selected observations.
- (NSString *)formattedTextForObservationIndexes:(NSIndexSet *)indexes
                                          format:(CSOCRFormatMode)format
                                          filter:(CSOCRExtractFilter)filter
                                   caseTransform:(CSOCRCaseTransform)caseTransform;

/// Returns indexes of observations matching the optional search query and/or smart extract filter.
- (NSIndexSet *)observationIndexesMatchingQuery:(nullable NSString *)query
                                         filter:(CSOCRExtractFilter)filter;

/// Returns the number of extracted unique items for the given filter within `indexes`.
- (NSUInteger)countForExtractFilter:(CSOCRExtractFilter)filter
                            indexes:(NSIndexSet *)indexes;

@end

/// On-device OCR (Vision framework) for inspecting and copying text out of a screenshot.
@interface TextRecognizer : NSObject

+ (void)recognizeObservationsInImage:(NSImage *)image
                          completion:(void (^)(CSTextRecognitionResult * _Nullable result, NSError * _Nullable error))completion;

/// Fast in-process recognition for single-region overlay text copy (skips worker process startup latency).
+ (void)recognizeQuickTextInImage:(NSImage *)image
                       completion:(void (^)(CSTextRecognitionResult * _Nullable result, NSError * _Nullable error))completion;

+ (nullable CSTextRecognitionResult *)recognizeObservationsInImageSync:(NSImage *)image
                                                                 error:(NSError * _Nullable * _Nullable)error;

+ (void)recognizeTextInImage:(NSImage *)image
                  completion:(void (^)(NSString * _Nullable text, NSError * _Nullable error))completion;

+ (nullable NSString *)recognizeTextInImageSync:(NSImage *)image
                                         error:(NSError * _Nullable * _Nullable)error;

/// Entry point for the short-lived `--ocr-worker <imagePath>` subprocess so Vision/Espresso/ANE caches are reclaimed by macOS immediately after OCR completes.
+ (int)runOCRWorkerWithImagePath:(NSString *)imagePath;

/// Terminates any in-flight `--ocr-worker` subprocess immediately.
+ (void)cancelActiveRecognition;

@end

NS_ASSUME_NONNULL_END
