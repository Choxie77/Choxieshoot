#import <Cocoa/Cocoa.h>
#import "TextRecognizer.h"

NS_ASSUME_NONNULL_BEGIN

@class TextRecognizerView;

@protocol TextRecognizerViewDelegate <NSObject>
- (void)textRecognizerView:(TextRecognizerView *)view didCopyText:(NSString *)text;
- (void)textRecognizerViewDidRequestSelectAllBlocks:(TextRecognizerView *)view;
- (void)textRecognizerViewDidRequestClearBlocks:(TextRecognizerView *)view;
- (void)textRecognizerViewDidRequestClose:(TextRecognizerView *)view;
@optional
- (void)textRecognizerViewDidRequestInvertBlocks:(TextRecognizerView *)view;
- (void)textRecognizerView:(TextRecognizerView *)view didHighlightMatchingIndexes:(nullable NSIndexSet *)indexes;
- (void)textRecognizerView:(TextRecognizerView *)view didCopyBlockIndexes:(NSIndexSet *)indexes appended:(BOOL)appended;
- (void)textRecognizerView:(TextRecognizerView *)view didOpenBarcodeURL:(NSURL *)url;
- (void)textRecognizerView:(TextRecognizerView *)view didChangePreferredSize:(NSSize)size;
@end

/// Pro interactive OCR inspector: live formatting (Lines / Single line / Paragraphs / Clean),
/// smart extract filters (All / Links / Emails / Numbers), block search, case transforms,
/// editable preview, Auto-copy & Close-after-copy toggles, and Copy / + Append / Copy all actions.
@interface TextRecognizerView : NSView

@property (nonatomic, weak, nullable) id<TextRecognizerViewDelegate> delegate;
@property (nonatomic, strong, nullable, readonly) CSTextRecognitionResult *result;
@property (nonatomic, readonly) CSOCRFormatMode formatMode;
@property (nonatomic, readonly) CSOCRExtractFilter extractFilter;
@property (nonatomic, readonly) CSOCRCaseTransform caseTransform;
@property (nonatomic) BOOL expanded;

- (NSSize)preferredSize;

/// Loads the recognition result and updates the text editor with the selected observation indexes.
- (void)updateWithResult:(nullable CSTextRecognitionResult *)result
         selectedIndexes:(NSIndexSet *)selectedIndexes;

/// Updates only the selected observation indexes (e.g. after clicking or dragging blocks on the canvas).
- (void)updateSelectedIndexes:(NSIndexSet *)selectedIndexes;

/// Returns the text that will be copied by the primary Copy action (highlighted substring if any, otherwise active text).
- (NSString *)effectiveTextToCopy;

/// Programmatic helpers for testing partial selection, barcode actions, and copy actions.
- (void)setHighlightedRange:(NSRange)range;
- (void)triggerCopySelection;
- (void)triggerAppendSelection;
- (void)triggerCopyAll;
- (void)triggerCopyBarcode;
- (BOOL)hasDetectedBarcodes;

@end

NS_ASSUME_NONNULL_END
