#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSFaceCamShape) {
    CSFaceCamShapeCircle = 0,
    CSFaceCamShapeRoundedSquare = 1,
    CSFaceCamShapeWide = 2
};

typedef NS_ENUM(NSInteger, CSFaceCamBorder) {
    CSFaceCamBorderNone = 0,
    CSFaceCamBorderWhite = 1,
    CSFaceCamBorderCoral = 2,
    CSFaceCamBorderDark = 3
};

FOUNDATION_EXPORT const CGFloat CSFaceCamSizeSmall;
FOUNDATION_EXPORT const CGFloat CSFaceCamSizeMedium;
FOUNDATION_EXPORT const CGFloat CSFaceCamSizeLarge;

/// Floating, movable, customizable Loom-style face cam bubble backed by AVCaptureVideoPreviewLayer.
/// Hover controls live in a separate companion panel with NSWindowSharingNone so they never appear in recordings.
@interface FaceCamBubbleWindow : NSPanel

@property (nonatomic, copy, nullable) NSString *cameraDeviceID;
@property (nonatomic) CGFloat bubbleDiameter;
@property (nonatomic) CSFaceCamShape shape;
@property (nonatomic) CSFaceCamBorder borderStyle;
@property (nonatomic) BOOL mirrored;
@property (nonatomic) CGFloat zoomLevel;
@property (nonatomic) NSRect constrainRect;

@property (nonatomic, strong, readonly) NSPanel *controlsPanel;
@property (nonatomic, strong, readonly) NSPanel *resizeHandlePanel;
@property (nonatomic, copy, nullable) dispatch_block_t onRequestClose;
@property (nonatomic, copy, nullable) dispatch_block_t onAppearanceChanged;

- (void)startCamera;
- (void)stopCamera;
- (void)setOverlayPresentation:(BOOL)isOverlay;
- (void)constrainToRect:(NSRect)rect animated:(BOOL)animated;
- (void)reloadFromPreferences;
- (void)dismissAll;

@end

NS_ASSUME_NONNULL_END
