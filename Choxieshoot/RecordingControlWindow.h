#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// The small bar shown while recording, plus a thin frame around the recorded area.
@interface RecordingControlWindow : NSPanel

- (instancetype)initWithRecordedScreenRect:(NSRect)screenRect
                                microphone:(BOOL)microphone
                               systemAudio:(BOOL)systemAudio;

@property (nonatomic, copy, nullable) void (^onPauseResume)(void);
@property (nonatomic, copy, nullable) void (^onStop)(void);
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@property (nonatomic, copy, nullable) void (^onToggleFaceCam)(void);
/// Called about once a second with the text on the clock.
@property (nonatomic, copy, nullable) void (^onTick)(NSString *clock);

/// Counts down from `seconds`, then calls `completion`. Zero starts straight away.
- (void)countDownFrom:(NSInteger)seconds completion:(dispatch_block_t)completion;
- (void)setPaused:(BOOL)paused;
- (void)setFaceCamEnabled:(BOOL)enabled;
- (void)dismissAllOverlays;

@end

NS_ASSUME_NONNULL_END
