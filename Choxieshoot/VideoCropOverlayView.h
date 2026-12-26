#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Crop box drawn over the video. All rectangles are in source pixels with the origin at the top-left.
@interface VideoCropOverlayView : NSView

- (instancetype)initWithFrame:(NSRect)frame videoSize:(NSSize)videoSize;

@property (nonatomic) NSSize videoSize;
@property (nonatomic) CGRect cropRect;
/// Width divided by height, or 0 for a free crop. Setting it reshapes the box around its centre.
@property (nonatomic) CGFloat aspectRatio;
/// Called while the user drags.
@property (nonatomic, copy, nullable) void (^onChange)(void);

- (void)reset;
@property (nonatomic, readonly) BOOL isCropped;

/// Where the video sits inside this view.
@property (nonatomic, readonly) NSRect videoFrame;

@end

NS_ASSUME_NONNULL_END
