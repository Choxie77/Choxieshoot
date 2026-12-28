#import "VideoPreviewWindow.h"
#import "CSControls.h"
#import "CSHoverTooltip.h"
#import "CSStudioServer.h"
#import "CSTheme.h"
#import "ChoxieshootPreferences.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <malloc/malloc.h>

static const CGFloat kHeader = 40.0;
static const CGFloat kTools = 46.0;
static const CGFloat kTimeline = 78.0;
static const CGFloat kFooter = 52.0;
static const CGFloat kMargin = 14.0;
static const CGFloat kGifMaxSide = 960.0;

static CGFloat const kSpeeds[] = {0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0};
static const NSInteger kSpeedCount = 7;

static NSString *Clock(NSTimeInterval seconds) {
    NSInteger tenths = (NSInteger)floor(MAX(0.0, seconds) * 10.0 + 0.0001);
    return [NSString stringWithFormat:@"%ld:%02ld.%ld", (long)tenths / 600, (long)(tenths / 10) % 60, (long)tenths % 10];
}

#pragma mark - Player stage

/// Shows the player with a crop and rotation applied by the compositor, so preview costs nothing.
@interface CSPlayerStage : NSView
@property (nonatomic, strong, readonly) AVPlayerLayer *playerLayer;
@property (nonatomic) CGSize videoSize;
@property (nonatomic) CGRect crop;
@property (nonatomic) NSInteger rotation;
@end

@implementation CSPlayerStage {
    CALayer *_frame;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.wantsLayer = YES;
        self.layer.backgroundColor = [NSColor blackColor].CGColor;
        self.layer.cornerRadius = CSRadiusMedium;
        self.layer.masksToBounds = YES;
        _frame = [CALayer layer];
        _frame.masksToBounds = YES;
        _playerLayer = [AVPlayerLayer layer];
        _playerLayer.videoGravity = AVLayerVideoGravityResize;
        [_frame addSublayer:_playerLayer];
        [self.layer addSublayer:_frame];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)setFrameSize:(NSSize)size { [super setFrameSize:size]; [self place]; }
- (void)setVideoSize:(CGSize)size { _videoSize = size; [self place]; }
- (void)setCrop:(CGRect)crop { _crop = crop; [self place]; }
- (void)setRotation:(NSInteger)rotation { _rotation = rotation; [self place]; }

- (void)place {
    CGSize bounds = self.bounds.size;
    CGRect crop = self.crop;
    if (crop.size.width < 1.0 || crop.size.height < 1.0 || bounds.width < 1.0) {
        return;
    }
    BOOL sideways = self.rotation % 180 != 0;
    CGFloat w = sideways ? crop.size.height : crop.size.width;
    CGFloat h = sideways ? crop.size.width : crop.size.height;
    CGFloat scale = MIN(bounds.width / w, bounds.height / h);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _frame.affineTransform = CGAffineTransformIdentity;
    _frame.bounds = CGRectMake(0, 0, crop.size.width * scale, crop.size.height * scale);
    _frame.position = CGPointMake(bounds.width / 2.0, bounds.height / 2.0);
    // Layer space points up, so clockwise is negative.
    _frame.affineTransform = CGAffineTransformMakeRotation(-self.rotation * M_PI / 180.0);
    _playerLayer.frame = CGRectMake(-crop.origin.x * scale,
                                    -(self.videoSize.height - CGRectGetMaxY(crop)) * scale,
                                    self.videoSize.width * scale, self.videoSize.height * scale);
    [CATransaction commit];
}

@end

#pragma mark - Editor state for undo

@interface CSEditorState : NSObject
@property (nonatomic, strong) CSCutList *cuts;
@property (nonatomic) CGRect crop;
@property (nonatomic) CGFloat aspect;
@property (nonatomic) NSInteger rotation;
@property (nonatomic) CGFloat speed;
@property (nonatomic) CGFloat volume;
@property (nonatomic) BOOL muted;
@end

@implementation CSEditorState
@end

#pragma mark - Window

@interface VideoPreviewWindow () <NSWindowDelegate>
@end

@implementation VideoPreviewWindow {
    AVPlayer *_player;
    id _timeObserver;
    id _endObserver;
    BOOL _seeking;
    NSTimeInterval _pendingSeek;     // NAN when none
    BOOL _resumeAfterScrub;
    BOOL _closed;
    BOOL _confirmedClose;

    NSInteger _rotation;
    CGFloat _speed;
    CGFloat _volume;
    BOOL _muted;
    double _frameRate;
    BOOL _hasAudio;
    NSMutableArray<CSEditorState *> *_undo;
    NSMutableArray<CSEditorState *> *_redo;
    NSURL *_savedURL;

    CSPlayerStage *_stage;
    NSTextField *_titleLabel;
    NSTextField *_infoLabel;
    NSView *_tools;
    NSView *_cropTools;
    NSView *_footer;
    NSTextField *_timeLabel;
    CSButton *_playButton, *_splitButton, *_removeButton, *_undoButton, *_redoButton;
    CSButton *_cropButton, *_rotateButton, *_muteButton;
    NSSlider *_volumeSlider;
    CSPopUp *_speedPopUp;
    CSSegments *_aspectSegments;
    NSTextField *_cropSizeLabel;
    CSButton *_cropResetButton, *_cropDoneButton;
    CSButton *_newButton, *_openButton, *_libraryButton, *_studioButton, *_frameButton, *_gifButton, *_copyButton, *_saveButton;

    AVAssetExportSession *_session;
    void (^_cancelGif)(void);
    NSView *_exportCover;
    NSProgressIndicator *_exportBar;
}

- (instancetype)initWithScreenRect:(NSRect)screenRect videoURL:(NSURL *)videoURL {
    NSScreen *screen = [NSScreen mainScreen];
    for (NSScreen *candidate in [NSScreen screens]) {
        if (NSIntersectsRect(candidate.frame, screenRect)) {
            screen = candidate;
            break;
        }
    }
    NSRect visible = screen != nil ? screen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:videoURL options:nil];
    CGSize size = [VideoEditorEngine displaySizeOfAsset:asset];
    if (size.width < 1.0 || size.height < 1.0) {
        size = CGSizeMake(1280, 720);
    }
    CGFloat chrome = kHeader + kTools + kTimeline + kFooter + 8.0;
    CGFloat backing = screen.backingScaleFactor ?: 2.0;
    CGFloat scale = MIN(1.0 / backing, MIN((NSWidth(visible) * 0.86 - kMargin * 2.0) / size.width,
                                          (NSHeight(visible) * 0.9 - chrome) / size.height));
    NSSize content = NSMakeSize(MAX(800.0, floor(size.width * scale) + kMargin * 2.0),
                                MAX(300.0, floor(size.height * scale)) + chrome);
    NSRect frame = NSMakeRect(floor(NSMidX(visible) - content.width / 2.0), floor(NSMidY(visible) - content.height / 2.0),
                              content.width, content.height);

    self = [super initWithContentRect:frame
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable |
                                       NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView)
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self == nil) {
        return nil;
    }
    _speed = 1.0;
    _volume = 1.0;
    _pendingSeek = NAN;
    _undo = [NSMutableArray array];
    _redo = [NSMutableArray array];

    self.title = @"Video";
    self.titlebarAppearsTransparent = YES;
    self.titleVisibility = NSWindowTitleHidden;
    self.contentMinSize = NSMakeSize(860.0, 460.0);
    self.releasedWhenClosed = NO;
    self.movableByWindowBackground = YES;
    self.backgroundColor = [CSTheme canvasBackdrop];
    self.delegate = self;
    [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    [self buildInterface];
    [self loadVideoURL:videoURL];
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }

- (void)setIsUnsavedRecording:(BOOL)unsaved {
    _isUnsavedRecording = unsaved;
    self.documentEdited = unsaved;
    [self refresh];
}

#pragma mark Building

- (CSButton *)button:(nullable NSString *)title symbol:(nullable NSString *)symbol kind:(CSButtonKind)kind action:(SEL)action
               about:(NSString *)about shortcut:(nullable NSString *)shortcut explanation:(NSString *)explanation {
    CSButton *button = [CSButton buttonWithTitle:title symbol:symbol kind:kind target:self action:action];
    button.accentColor = [CSTheme videoAccent];
    button.onAccentColor = [CSTheme onVideoAccent];
    [button setAccessibilityLabel:about];
    [[CSHoverTooltipManager sharedManager] registerView:button title:about shortcut:shortcut explanation:explanation];
    return button;
}

- (void)buildInterface {
    NSView *content = self.contentView;
    CGFloat w = NSWidth(content.bounds), h = NSHeight(content.bounds);

    _titleLabel = [CSControls labelWithString:@"" size:12.5 weight:NSFontWeightSemibold color:[CSTheme text]];
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [content addSubview:_titleLabel];
    _infoLabel = [CSControls labelWithString:@"" size:11.5 weight:NSFontWeightRegular color:[CSTheme mutedText]];
    _infoLabel.font = [NSFont monospacedDigitSystemFontOfSize:11.5 weight:NSFontWeightRegular];
    _infoLabel.alignment = NSTextAlignmentRight;
    [content addSubview:_infoLabel];

    CGFloat stageY = kFooter + kTimeline + kTools;
    NSRect stageFrame = NSMakeRect(kMargin, stageY, w - kMargin * 2.0, h - stageY - kHeader);
    _stage = [[CSPlayerStage alloc] initWithFrame:stageFrame];
    _stage.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:_stage];
    _cropOverlay = [[VideoCropOverlayView alloc] initWithFrame:stageFrame videoSize:NSMakeSize(16, 9)];
    _cropOverlay.autoresizingMask = _stage.autoresizingMask;
    _cropOverlay.hidden = YES;
    [content addSubview:_cropOverlay];

    __weak typeof(self) weakSelf = self;
    _cropOverlay.onChange = ^{ [weakSelf refresh]; };

    // Tools row
    _tools = [[NSView alloc] initWithFrame:NSMakeRect(0, kFooter + kTimeline, w, kTools)];
    _tools.autoresizingMask = NSViewWidthSizable;
    [content addSubview:_tools];
    _playButton = [self button:nil symbol:@"play.fill" kind:CSButtonKindPlain action:@selector(togglePlay:)
                         about:@"Play or pause" shortcut:@"Space" explanation:@"Plays the video the way it will be exported, skipping removed parts."];
    _timeLabel = [CSControls labelWithString:@"" size:12.0 weight:NSFontWeightMedium color:[CSTheme mutedText]];
    _timeLabel.font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
    _splitButton = [self button:@"Split" symbol:@"scissors" kind:CSButtonKindPlain action:@selector(splitAtPlayhead:)
                          about:@"Split at the playhead" shortcut:@"S" explanation:@"Cuts the clip in two at the playhead. Split again further on, then remove the piece in between."];
    _removeButton = [self button:@"Remove" symbol:@"trash" kind:CSButtonKindPlain action:@selector(removeOrRestorePiece:)
                           about:@"Remove or restore a piece" shortcut:@"Delete" explanation:@"Takes the selected piece out of the video. Select a removed piece and press it again to bring it back."];
    _undoButton = [self button:nil symbol:@"arrow.uturn.backward" kind:CSButtonKindGhost action:@selector(undo:)
                         about:@"Undo" shortcut:@"⌘Z" explanation:@"Takes back the last edit: cuts, crop, rotation, speed or sound."];
    _redoButton = [self button:nil symbol:@"arrow.uturn.forward" kind:CSButtonKindGhost action:@selector(redo:)
                         about:@"Redo" shortcut:@"⇧⌘Z" explanation:@"Puts back the edit you just undid."];
    _cropButton = [self button:@"Crop" symbol:@"crop" kind:CSButtonKindPlain action:@selector(toggleCropMode:)
                         about:@"Crop the picture" shortcut:@"C" explanation:@"Drag a box over the part of the picture to keep, or pick a shape such as 9:16."];
    _rotateButton = [self button:nil symbol:@"rotate.right" kind:CSButtonKindPlain action:@selector(rotateClicked:)
                           about:@"Rotate 90° clockwise" shortcut:@"R" explanation:@"Turns the picture a quarter turn to the right."];
    _muteButton = [self button:nil symbol:@"speaker.wave.2.fill" kind:CSButtonKindPlain action:@selector(toggleMute:)
                         about:@"Sound on or off" shortcut:@"M" explanation:@"Leaves the sound out of the preview and the export."];
    _volumeSlider = [[NSSlider alloc] initWithFrame:NSMakeRect(0, 0, 66.0, 18.0)];
    _volumeSlider.controlSize = NSControlSizeSmall;
    _volumeSlider.minValue = 0.0;
    _volumeSlider.maxValue = 1.0;
    _volumeSlider.doubleValue = 1.0;
    _volumeSlider.trackFillColor = [CSTheme videoAccent];
    _volumeSlider.target = self;
    _volumeSlider.action = @selector(volumeChanged:);
    [_volumeSlider setAccessibilityLabel:@"Volume"];
    [[CSHoverTooltipManager sharedManager] registerView:_volumeSlider title:@"Volume" shortcut:nil
                                            explanation:@"Adjusts playback and exported audio volume (0–100%)."];
    _speedPopUp = [[CSPopUp alloc] initWithFrame:NSZeroRect];
    _speedPopUp.accentColor = [CSTheme videoAccent];
    NSMutableArray<NSString *> *speeds = [NSMutableArray array];
    for (NSInteger i = 0; i < kSpeedCount; i++) {
        [speeds addObject:[NSString stringWithFormat:@"%g×", kSpeeds[i]]];
    }
    _speedPopUp.items = speeds;
    _speedPopUp.selectedIndex = 2;
    _speedPopUp.onSelect = ^(NSInteger index) { [weakSelf changeSpeed:kSpeeds[index]]; };
    [[CSHoverTooltipManager sharedManager] registerView:_speedPopUp title:@"Speed" shortcut:nil
                                            explanation:@"Speeds the video up or slows it down, for playback and export."];
    for (NSView *view in @[_playButton, _timeLabel, _splitButton, _removeButton, _undoButton, _redoButton,
                           _cropButton, _rotateButton, _muteButton, _volumeSlider, _speedPopUp]) {
        [_tools addSubview:view];
    }

    // Crop row replaces the tools row while the crop box is open
    _cropTools = [[NSView alloc] initWithFrame:_tools.frame];
    _cropTools.autoresizingMask = NSViewWidthSizable;
    _cropTools.hidden = YES;
    [content addSubview:_cropTools];
    _aspectSegments = [[CSSegments alloc] initWithFrame:NSZeroRect];
    _aspectSegments.labels = @[@"Free", @"16:9", @"9:16", @"1:1", @"4:5", @"4:3"];
    _aspectSegments.accentColor = [CSTheme videoAccent];
    _aspectSegments.onSelect = ^(NSInteger index) {
        static const CGFloat ratios[] = {0.0, 16.0 / 9.0, 9.0 / 16.0, 1.0, 4.0 / 5.0, 4.0 / 3.0};
        weakSelf.cropOverlay.aspectRatio = ratios[index];
    };
    _cropSizeLabel = [CSControls labelWithString:@"" size:12.0 weight:NSFontWeightMedium color:[CSTheme mutedText]];
    _cropSizeLabel.font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
    _cropResetButton = [self button:@"Reset" symbol:nil kind:CSButtonKindPlain action:@selector(resetCrop:)
                              about:@"Reset the crop" shortcut:nil explanation:@"Goes back to the whole picture."];
    _cropDoneButton = [self button:@"Done" symbol:nil kind:CSButtonKindPrimary action:@selector(toggleCropMode:)
                             about:@"Finish cropping" shortcut:@"↩" explanation:@"Keeps this crop and shows the result."];
    for (NSView *view in @[_aspectSegments, _cropSizeLabel, _cropResetButton, _cropDoneButton]) {
        [_cropTools addSubview:view];
    }

    _timeline = [[VideoTimelineView alloc] initWithFrame:NSMakeRect(kMargin - 10.0, kFooter, w - (kMargin - 10.0) * 2.0, kTimeline)];
    _timeline.autoresizingMask = NSViewWidthSizable;
    [content addSubview:_timeline];
    _timeline.onSeek = ^(NSTimeInterval time) { [weakSelf seekTo:time]; };
    _timeline.onScrubbing = ^(BOOL active) { [weakSelf scrubbing:active]; };
    _timeline.onWillEdit = ^{ [weakSelf remember]; };
    _timeline.onDidEdit = ^{ [weakSelf refresh]; };
    _timeline.onSelectionChanged = ^{ [weakSelf refresh]; };

    // Footer
    _footer = [CSControls fillViewWithFrame:NSMakeRect(0, 0, w, kFooter) color:[CSTheme controlSurface]];
    _footer.autoresizingMask = NSViewWidthSizable;
    [content addSubview:_footer];
    _newButton = [self button:@"New recording" symbol:nil kind:CSButtonKindGhost action:@selector(newRecording:)
                        about:@"New recording" shortcut:@"⌘N" explanation:@"Closes this video and picks a new area to record."];
    _openButton = [self button:@"Open…" symbol:nil kind:CSButtonKindGhost action:@selector(openVideo:)
                         about:@"Open a video" shortcut:@"⌘O" explanation:@"Edits an MP4 or MOV from your Mac. You can also drop a file on this window."];
    _libraryButton = [self button:nil symbol:@"bookmark" kind:CSButtonKindPlain action:@selector(saveToLibrary:)
                            about:@"Save to Library" shortcut:@"⌘L"
                      explanation:@"Saves this video to your Choxieshoot Library without opening the browser."];
    _studioButton = [self button:@"Open Studio" symbol:@"slider.horizontal.3" kind:CSButtonKindStudio action:@selector(openInBrowserStudio:)
                           about:@"Open in Browser Studio" shortcut:@"⌘B"
                     explanation:@"Opens motion-blur zooms, studio backdrops, cinematic looks, transcription, captions, silence cuts, and share links in your browser."];
    _studioButton.hint = @"⌘B";
    _studioButton.symbolSize = 12.0;
    _frameButton = [self button:@"Copy frame" symbol:@"camera" kind:CSButtonKindPlain action:@selector(copyFrame:)
                          about:@"Copy this frame" shortcut:@"⇧⌘C" explanation:@"Puts the frame on screen on the clipboard as an image, with crop and rotation applied."];
    _gifButton = [self button:@"GIF" symbol:nil kind:CSButtonKindPlain action:@selector(gifClicked:)
                        about:@"Export a GIF" shortcut:@"⌘G" explanation:@"Saves the edited video as a looping GIF, at most 960 pixels on its longest side."];
    _copyButton = [self button:@"Copy" symbol:@"doc.on.doc" kind:CSButtonKindPlain action:@selector(copyClicked:)
                         about:@"Copy the video" shortcut:@"⌘C" explanation:@"Exports if needed, then puts the video file on the clipboard, ready to paste into a chat."];
    _saveButton = [self button:@"Save" symbol:@"square.and.arrow.down" kind:CSButtonKindPrimary action:@selector(saveClicked:)
                         about:@"Save as MP4" shortcut:@"⌘S" explanation:@"Exports the edited video to a file."];
    for (NSView *view in @[_newButton, _openButton, _libraryButton, _studioButton, _frameButton, _gifButton, _copyButton, _saveButton]) {
        [_footer addSubview:view];
    }
    [self layoutControls];
}

/// Lays views out left to right with `gap` between them, centred on `midY`.
static CGFloat PlaceRow(NSArray<NSView *> *views, CGFloat x, CGFloat midY, CGFloat gap) {
    for (NSView *view in views) {
        CGFloat width = NSWidth(view.frame);
        if ([view isKindOfClass:[CSPopUp class]]) {
            width = 74.0;
        } else if ([view isKindOfClass:[NSSlider class]]) {
            width = 66.0;
        } else if ([view isKindOfClass:[CSButton class]]) {
            width = MAX(32.0, [(CSButton *)view fittingWidth]);
        } else if ([view isKindOfClass:[CSSegments class]]) {
            width = [(CSSegments *)view fittingWidth];
        }
        CGFloat height = [view isKindOfClass:[NSTextField class]] ? 16.0 : ([view isKindOfClass:[NSSlider class]] ? 18.0 : 30.0);
        view.frame = NSMakeRect(x, floor(midY - height / 2.0), width, height);
        x += width + gap;
    }
    return x;
}

static CGFloat RowWidth(NSArray<NSView *> *views, CGFloat gap) {
    return PlaceRow(views, 0.0, 0.0, gap) - gap;
}

- (void)layoutControls {
    CGFloat w = NSWidth(self.contentView.bounds), h = NSHeight(self.contentView.bounds);
    _titleLabel.frame = NSMakeRect(80.0, h - 28.0, floor(w * 0.45), 17.0);
    _infoLabel.frame = NSMakeRect(NSMaxX(_titleLabel.frame) + 8.0, h - 28.0, w - NSMaxX(_titleLabel.frame) - 8.0 - kMargin, 16.0);

    CGFloat mid = kTools / 2.0;
    _timeLabel.frame = NSMakeRect(0, 0, 118.0, 16.0);
    CGFloat left = PlaceRow(@[_playButton, _timeLabel], kMargin, mid, 10.0);
    NSArray *edits = @[_splitButton, _removeButton, _undoButton, _redoButton];
    NSArray *picture = @[_cropButton, _rotateButton, _muteButton, _volumeSlider, _speedPopUp];
    CGFloat right = w - kMargin - RowWidth(picture, 6.0);
    CGFloat centre = floor((w - RowWidth(edits, 6.0)) / 2.0);
    PlaceRow(edits, MIN(MAX(centre, left), right - RowWidth(edits, 6.0) - 6.0), mid, 6.0);
    PlaceRow(picture, right, mid, 6.0);

    _cropSizeLabel.frame = NSMakeRect(0, 0, 110.0, 16.0);
    PlaceRow(@[_aspectSegments, _cropSizeLabel], kMargin, mid, 14.0);
    NSArray *finish = @[_cropResetButton, _cropDoneButton];
    PlaceRow(finish, w - kMargin - RowWidth(finish, 6.0), mid, 6.0);

    PlaceRow(@[_newButton, _openButton], kMargin - 6.0, kFooter / 2.0, 2.0);
    NSArray *output = @[_libraryButton, _studioButton, _frameButton, _gifButton, _copyButton, _saveButton];
    PlaceRow(output, w - kMargin - RowWidth(output, 6.0), kFooter / 2.0, 6.0);
}

- (void)windowDidResize:(NSNotification *)notification { [self layoutControls]; }

- (void)toast:(NSString *)message {
    [CSControls showToast:message inView:self.contentView bottom:kFooter + kTimeline + kTools + 12.0 duration:2.0];
}

#pragma mark Loading

- (BOOL)loadVideoURL:(NSURL *)newURL {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:newURL options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    NSTimeInterval duration = CMTimeGetSeconds(asset.duration);
    if (track == nil || !(duration > 0.0)) {
        return NO;
    }
    [self detachPlayer];
    _videoURL = newURL;
    _savedURL = nil;
    _duration = duration;
    _videoSize = [VideoEditorEngine displaySizeOfAsset:asset];
    _frameRate = track.nominalFrameRate > 1.0 ? track.nominalFrameRate : 30.0;
    _hasAudio = [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
    _rotation = 0;
    _speed = 1.0;
    _volume = 1.0;
    _muted = NO;
    _libraryButton.active = NO;
    _libraryButton.symbolName = @"bookmark";
    [_undo removeAllObjects];
    [_redo removeAllObjects];

    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    item.audioTimePitchAlgorithm = AVAudioTimePitchAlgorithmTimeDomain;
    _player = [AVPlayer playerWithPlayerItem:item];
    _player.actionAtItemEnd = AVPlayerActionAtItemEndPause;
    _stage.playerLayer.player = _player;
    _stage.videoSize = _videoSize;
    _cropOverlay.videoSize = _videoSize;
    _aspectSegments.selectedIndex = 0;
    _timeline.cuts = [CSCutList wholeClipOfDuration:duration];
    _timeline.selectedPiece = -1;
    [_timeline loadThumbnailsFromAsset:asset];

    __weak typeof(self) weakSelf = self;
    _timeObserver = [_player addPeriodicTimeObserverForInterval:CMTimeMake(1, 60) queue:dispatch_get_main_queue()
                                                     usingBlock:^(CMTime time) { [weakSelf playerReached:CMTimeGetSeconds(time)]; }];
    _endObserver = [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                                                                     object:item queue:[NSOperationQueue mainQueue]
                                                                 usingBlock:^(NSNotification *note) { [weakSelf finishedPlaying]; }];

    NSNumber *bytes = nil;
    [newURL getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
    _infoLabel.stringValue = [NSString stringWithFormat:@"%.0f × %.0f   %.0f fps   %@", _videoSize.width, _videoSize.height,
                              round(_frameRate), [NSByteCountFormatter stringFromByteCount:bytes.longLongValue
                                                                                countStyle:NSByteCountFormatterCountStyleFile]];
    _muteButton.enabled = _hasAudio;
    _volumeSlider.enabled = _hasAudio;
    [self refresh];
    return YES;
}

- (void)detachPlayer {
    [_player pause];
    if (_timeObserver != nil) {
        [_player removeTimeObserver:_timeObserver];
        _timeObserver = nil;
    }
    if (_endObserver != nil) {
        [[NSNotificationCenter defaultCenter] removeObserver:_endObserver];
        _endObserver = nil;
    }
    _stage.playerLayer.player = nil;
    [_player replaceCurrentItemWithPlayerItem:nil];
    _player = nil;
    _seeking = NO;
    _pendingSeek = NAN;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender { return NSDragOperationCopy; }

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSURL *url = [NSURL URLFromPasteboard:sender.draggingPasteboard];
    if (url == nil || self.isExporting) {
        return NO;
    }
    [self replaceVideoWith:url];
    return YES;
}

/// Loads another file, asking first if a new recording would be lost.
- (void)replaceVideoWith:(NSURL *)url {
    [self confirmLosingRecording:^{
        if ([self loadVideoURL:url]) {
            self.isUnsavedRecording = NO;
        } else {
            [self toast:@"That file is not a video this Mac can open"];
        }
    }];
}

#pragma mark Playback

- (BOOL)isPlaying { return _player.rate > 0.0; }

- (void)play {
    NSTimeInterval start = [_timeline.cuts nextKeptTimeFrom:_timeline.currentTime];
    BOOL atEnd = isnan(start) || _timeline.currentTime >= _duration - 0.05;
    if (atEnd) {
        start = _timeline.cuts.firstKeptTime;
    }
    if (fabs(start - _timeline.currentTime) > 0.01) {
        [self seekTo:start];
        _timeline.currentTime = start;
    }
    _player.muted = _muted;
    _player.volume = (float)_volume;
    _player.rate = (float)_speed;
    [self refresh];
}

- (void)pause {
    [_player pause];
    [self refresh];
}

- (void)togglePlay:(nullable id)sender { [self isPlaying] ? [self pause] : [self play]; }

- (void)playerReached:(NSTimeInterval)time {
    if (_player == nil || _seeking || ![self isPlaying]) {
        return;
    }
    NSTimeInterval next = [_timeline.cuts nextKeptTimeFrom:time];
    if (isnan(next)) {
        [self finishedPlaying];
        return;
    }
    if (next > time + 0.001) {
        [self seekTo:next];
    }
    _timeline.currentTime = next;
    [self refreshTime];
}

- (void)finishedPlaying {
    // Loop, the way it would in a chat or a README.
    if (_player != nil && !_closed) {
        NSTimeInterval start = _timeline.cuts.firstKeptTime;
        _timeline.currentTime = start;
        [self seekTo:start];
        _player.rate = (float)_speed;
    }
}

/// Seeks one at a time and always ends on the latest request, so scrubbing stays smooth.
- (void)seekTo:(NSTimeInterval)time {
    [self refreshTime];
    if (_seeking) {
        _pendingSeek = time;
        return;
    }
    _seeking = YES;
    __weak typeof(self) weakSelf = self;
    [_player seekToTime:CMTimeMakeWithSeconds(MIN(time, MAX(0.0, _duration - 0.01)), 60000)
        toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) {
                return;
            }
            self->_seeking = NO;
            NSTimeInterval pending = self->_pendingSeek;
            self->_pendingSeek = NAN;
            if (!isnan(pending)) {
                [self seekTo:pending];
            }
        });
    }];
}

- (void)scrubbing:(BOOL)active {
    if (active) {
        _resumeAfterScrub = [self isPlaying];
        [_player pause];
    } else if (_resumeAfterScrub) {
        _resumeAfterScrub = NO;
        [self play];
    }
    [self refresh];
}

- (void)stepFrames:(NSInteger)frames {
    [self pause];
    _timeline.currentTime += (NSTimeInterval)frames / _frameRate;
    [self seekTo:_timeline.currentTime];
}

#pragma mark Edits and undo

- (CSEditorState *)state {
    CSEditorState *state = [[CSEditorState alloc] init];
    state.cuts = _timeline.cuts;
    state.crop = _cropOverlay.cropRect;
    state.aspect = _cropOverlay.aspectRatio;
    state.rotation = _rotation;
    state.speed = _speed;
    state.volume = _volume;
    state.muted = _muted;
    return state;
}

- (void)remember {
    [_undo addObject:[self state]];
    if (_undo.count > 100) {
        [_undo removeObjectAtIndex:0];
    }
    [_redo removeAllObjects];
}

- (void)restore:(CSEditorState *)state {
    _timeline.cuts = state.cuts;
    _timeline.selectedPiece = -1;
    _cropOverlay.cropRect = state.crop;
    _rotation = state.rotation;
    _volume = state.volume;
    _muted = state.muted;
    _player.muted = _muted;
    _player.volume = (float)_volume;
    [self applySpeed:state.speed];
    [self refresh];
}

- (void)undoEdit {
    if (_undo.count > 0) {
        [_redo addObject:[self state]];
        CSEditorState *state = _undo.lastObject;
        [_undo removeLastObject];
        [self restore:state];
    }
}

- (void)redoEdit {
    if (_redo.count > 0) {
        [_undo addObject:[self state]];
        CSEditorState *state = _redo.lastObject;
        [_redo removeLastObject];
        [self restore:state];
    }
}

- (void)undo:(nullable id)sender { [self undoEdit]; }
- (void)redo:(nullable id)sender { [self redoEdit]; }

- (CSVideoEdit *)edit {
    CSVideoEdit *edit = [[CSVideoEdit alloc] init];
    edit.keptRanges = _timeline.cuts.isEdited ? _timeline.cuts.keptRanges : @[];
    edit.cropRect = _cropOverlay.isCropped ? _cropOverlay.cropRect : CGRectZero;
    edit.rotation = _rotation;
    edit.speed = _speed;
    edit.volume = _volume;
    edit.muted = _muted;
    return edit;
}

- (void)setEdit:(CSVideoEdit *)edit {
    [self remember];
    CSCutList *cuts = [CSCutList wholeClipOfDuration:_duration];
    NSTimeInterval cursor = 0.0;
    for (NSValue *value in edit.keptRanges) {
        cuts = [cuts removingFrom:cursor to:CMTimeGetSeconds(value.CMTimeRangeValue.start)] ?: cuts;
        cursor = CMTimeGetSeconds(CMTimeRangeGetEnd(value.CMTimeRangeValue));
    }
    if (edit.keptRanges.count > 0) {
        cuts = [cuts removingFrom:cursor to:_duration] ?: cuts;
    }
    _timeline.cuts = cuts;
    _cropOverlay.cropRect = edit.cropRect;
    _rotation = ((edit.rotation % 360) + 360) % 360;
    _volume = MIN(MAX(edit.volume, 0.0), 1.0);
    _muted = edit.muted;
    _player.volume = (float)_volume;
    _player.muted = _muted;
    [self applySpeed:edit.speed];
    [self refresh];
}

- (void)applyCuts:(nullable CSCutList *)cuts elseSay:(NSString *)message {
    if (cuts == nil) {
        [self toast:message];
        return;
    }
    [self remember];
    _timeline.cuts = cuts;
    [self refresh];
}

- (void)splitAtPlayhead:(nullable id)sender {
    NSTimeInterval time = _timeline.currentTime;
    CSCutList *cuts = [_timeline.cuts splitAt:time];
    [self applyCuts:cuts elseSay:@"Move the playhead to where you want the split"];
    if (cuts != nil) {
        _timeline.selectedPiece = [cuts pieceAtTime:time + 0.001];
    }
}

- (void)removeOrRestorePiece:(nullable id)sender {
    CSCutList *cuts = _timeline.cuts;
    NSInteger piece = _timeline.selectedPiece;
    if (piece < 0) {
        piece = cuts.count > 1 ? [cuts pieceAtTime:_timeline.currentTime] : -1;
    }
    if (piece < 0) {
        [self toast:@"Split the clip first, or Shift-drag over the part to remove"];
        return;
    }
    BOOL remove = ![cuts isPieceRemoved:piece];
    [self applyCuts:[cuts settingPiece:piece removed:remove] elseSay:@"At least one piece has to stay"];
    if (remove && self.isPlaying == NO) {
        NSTimeInterval next = [_timeline.cuts nextKeptTimeFrom:_timeline.currentTime];
        _timeline.currentTime = isnan(next) ? _timeline.cuts.firstKeptTime : next;
        [self seekTo:_timeline.currentTime];
    }
}

- (void)trimStartToPlayhead:(nullable id)sender {
    [self applyCuts:[_timeline.cuts removingFrom:0.0 to:_timeline.currentTime] elseSay:@"The playhead is already at the start"];
}

- (void)trimEndToPlayhead:(nullable id)sender {
    [self applyCuts:[_timeline.cuts removingFrom:_timeline.currentTime to:_duration] elseSay:@"The playhead is already at the end"];
}

- (void)rotateClicked:(nullable id)sender {
    [self remember];
    _rotation = (_rotation + 90) % 360;
    [self refresh];
}

- (void)toggleMute:(nullable id)sender {
    if (!_hasAudio) {
        return;
    }
    [self remember];
    _muted = !_muted;
    _player.muted = _muted;
    [self refresh];
}

- (void)volumeChanged:(NSSlider *)sender {
    if (!_hasAudio) {
        return;
    }
    CGFloat next = MIN(MAX((CGFloat)sender.doubleValue, 0.0), 1.0);
    if (fabs(next - _volume) < 0.005) {
        return;
    }
    NSEvent *event = NSApp.currentEvent;
    if (event.type == NSEventTypeLeftMouseDown || event.type == NSEventTypeKeyDown) {
        [self remember];
    }
    _volume = next;
    if (next > 0.0 && _muted) {
        _muted = NO;
    }
    _player.volume = (float)_volume;
    _player.muted = _muted;
    [self refresh];
}

- (void)applySpeed:(CGFloat)speed {
    _speed = speed >= 0.25 && speed <= 4.0 ? speed : 1.0;
    for (NSInteger i = 0; i < kSpeedCount; i++) {
        if (fabs(kSpeeds[i] - _speed) < 0.01) {
            _speedPopUp.selectedIndex = i;
        }
    }
    if ([self isPlaying]) {
        _player.rate = (float)_speed;
    }
}

- (void)changeSpeed:(CGFloat)speed {
    [self remember];
    [self applySpeed:speed];
    [self refresh];
}

- (void)toggleCropMode:(nullable id)sender {
    _isCropping = !_isCropping;
    if (_isCropping) {
        [self remember];
    } else {
        // Opening and closing the crop box without changing it is not an edit.
        CSEditorState *before = _undo.lastObject;
        if (before != nil && CGRectEqualToRect(before.crop, _cropOverlay.cropRect)) {
            [_undo removeLastObject];
        }
    }
    [self refresh];
}

- (void)resetCrop:(nullable id)sender {
    [_cropOverlay reset];
    _aspectSegments.selectedIndex = 0;
    [self refresh];
}

#pragma mark Refresh

- (void)refreshTime {
    NSString *text = [NSString stringWithFormat:@"%@ / %@", Clock(_timeline.currentTime), Clock(_duration)];
    if (![text isEqualToString:_timeLabel.stringValue]) {
        _timeLabel.stringValue = text;
    }
}

- (void)refresh {
    _cropOverlay.hidden = !_isCropping;
    _cropTools.hidden = !_isCropping;
    _tools.hidden = _isCropping;
    CGRect full = CGRectMake(0, 0, _videoSize.width, _videoSize.height);
    _stage.crop = _isCropping || !_cropOverlay.isCropped ? full : _cropOverlay.cropRect;
    _stage.rotation = _isCropping ? 0 : _rotation;

    CGRect crop = _cropOverlay.cropRect;
    _cropSizeLabel.stringValue = [NSString stringWithFormat:@"%.0f × %.0f", crop.size.width, crop.size.height];
    _cropButton.active = _cropOverlay.isCropped;
    _rotateButton.active = _rotation != 0;
    _muteButton.active = _muted || _volume <= 0.001;
    _muteButton.symbolName = (_muted || !_hasAudio || _volume <= 0.001) ? @"speaker.slash.fill" : @"speaker.wave.2.fill";
    _volumeSlider.doubleValue = _muted ? 0.0 : _volume;
    _speedPopUp.active = fabs(_speed - 1.0) > 0.01;
    _playButton.symbolName = [self isPlaying] ? @"pause.fill" : @"play.fill";
    _undoButton.enabled = _undo.count > 0;
    _redoButton.enabled = _redo.count > 0;

    NSInteger piece = _timeline.selectedPiece;
    BOOL restoring = piece >= 0 && [_timeline.cuts isPieceRemoved:piece];
    _removeButton.title = restoring ? @"Restore" : @"Remove";
    _removeButton.symbolName = restoring ? @"arrow.uturn.left" : @"trash";
    _removeButton.enabled = _timeline.cuts.count > 1;

    NSString *name = self.isUnsavedRecording ? @"New recording" : (_savedURL ?: _videoURL).lastPathComponent;
    NSTimeInterval length = _timeline.cuts.keptDuration / _speed;
    BOOL lengthChanged = fabs(length - _duration) > 0.05;
    _titleLabel.stringValue = lengthChanged ? [NSString stringWithFormat:@"%@   %@", name, Clock(length)] : name ?: @"";
    self.title = name ?: @"Video";
    [self refreshTime];
    [self layoutControls];
}

#pragma mark Export

- (void)showExportCover:(NSString *)title {
    [self hideExportCover];
    [self pause];
    _isExporting = YES;
    NSView *content = self.contentView;
    _exportCover = [CSControls fillViewWithFrame:content.bounds color:[[CSTheme surface] colorWithAlphaComponent:0.9]];
    _exportCover.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _exportCover.layer.zPosition = 50;
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(floor(NSMidX(content.bounds) - 130.0), floor(NSMidY(content.bounds) - 44.0), 260.0, 88.0)];
    box.autoresizingMask = NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin | NSViewMaxYMargin;
    NSTextField *label = [CSControls labelWithString:title size:13.0 weight:NSFontWeightSemibold color:[CSTheme text]];
    label.alignment = NSTextAlignmentCenter;
    label.frame = NSMakeRect(0, 68.0, 260.0, 18.0);
    [box addSubview:label];
    _exportBar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(0, 46.0, 260.0, 12.0)];
    _exportBar.indeterminate = NO;
    _exportBar.maxValue = 1.0;
    [box addSubview:_exportBar];
    CSButton *cancel = [CSButton buttonWithTitle:@"Cancel" symbol:nil kind:CSButtonKindPlain target:self action:@selector(cancelExport)];
    cancel.frame = NSMakeRect(90.0, 4.0, 80.0, 28.0);
    [box addSubview:cancel];
    [_exportCover addSubview:box];
    [content addSubview:_exportCover];
}

- (void)showProgress:(float)progress { _exportBar.doubleValue = progress; }

- (void)hideExportCover {
    [_exportCover removeFromSuperview];
    _exportCover = nil;
    _exportBar = nil;
    _isExporting = NO;
}

- (void)finishExport:(BOOL)success error:(nullable NSError *)error completion:(nullable CSExportCompletion)completion {
    _session = nil;
    _cancelGif = nil;
    [self hideExportCover];
    if (!success && !_closed) {
        if (error.code == NSUserCancelledError) {
            [self toast:@"Export cancelled"];
        } else {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"The video could not be exported";
            alert.informativeText = error.localizedDescription ?: @"macOS did not give a reason.";
            [alert beginSheetModalForWindow:self completionHandler:nil];
        }
    }
    if (completion != nil) {
        completion(success, error);
    }
}

- (void)exportToURL:(NSURL *)destination completion:(nullable CSExportCompletion)completion {
    if (self.isExporting) {
        return;
    }
    if (destination.pathExtension.length == 0) {
        destination = [destination URLByAppendingPathExtension:@"mp4"];
    }
    [self showExportCover:@"Exporting video"];
    __weak typeof(self) weakSelf = self;
    _session = [VideoEditorEngine exportVideoAtURL:_videoURL edit:self.edit toDestination:destination
                                          progress:^(float progress) {
        [weakSelf showProgress:progress];
    } completion:^(BOOL success, NSError *error) {
        [weakSelf finishExport:success error:error completion:completion];
    }];
}

- (void)exportGifToURL:(NSURL *)destination completion:(nullable CSExportCompletion)completion {
    if (self.isExporting) {
        return;
    }
    [self showExportCover:@"Making GIF"];
    __weak typeof(self) weakSelf = self;
    _cancelGif = [VideoEditorEngine exportGifAtURL:_videoURL edit:self.edit fps:15.0 maxDimension:kGifMaxSide
                                     toDestination:destination progress:^(float progress) {
        [weakSelf showProgress:progress];
    } completion:^(BOOL success, NSError *error) {
        [weakSelf finishExport:success error:error completion:completion];
    }];
}

- (void)cancelExport {
    [_session cancelExport];
    if (_cancelGif != nil) {
        _cancelGif();
    }
}

/// Asks for a destination, or uses the save folder if the user turned the question off.
- (void)chooseDestinationWithExtension:(NSString *)extension then:(void (^)(NSURL *url))block {
    NSURL *folder = [CSPrefs saveFolder];
    [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    if (![CSPrefs boolForKey:CSAskWhereToSaveKey]) {
        block([CSPrefs newFileURLWithExtension:extension]);
        return;
    }
    if (self.attachedSheet != nil) {
        return;
    }
    [NSApp activateIgnoringOtherApps:YES];
    [self makeKeyAndOrderFront:nil];
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.canCreateDirectories = YES;
    panel.directoryURL = folder;
    panel.nameFieldStringValue = [CSPrefs newFileNameWithExtension:extension];
    panel.allowedContentTypes = [extension isEqualToString:@"gif"] ? @[UTTypeGIF] : @[UTTypeMPEG4Movie, UTTypeQuickTimeMovie];
    [panel beginSheetModalForWindow:self completionHandler:^(NSModalResponse response) {
        NSURL *url = panel.URL;
        if (response == NSModalResponseOK && url != nil) {
            // Let the sheet finish closing before the export cover goes up.
            dispatch_async(dispatch_get_main_queue(), ^{ block(url); });
        }
    }];
}

- (void)saveToLibrary:(nullable id)sender {
    [self pause];
    if (_videoURL == nil) {
        [self toast:@"No video loaded"];
        return;
    }
    NSString *name = self.isUnsavedRecording ? @"New Recording" : (_savedURL ?: _videoURL).lastPathComponent.stringByDeletingPathExtension;
    NSError *error = nil;
    NSString *sessionID = [[CSStudioServer sharedServer] saveVideoToLibrary:_videoURL title:name edit:self.edit pinned:YES error:&error];
    if (sessionID == nil) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not save to Library";
        alert.informativeText = error.localizedDescription ?: @"The video could not be saved.";
        [alert beginSheetModalForWindow:self completionHandler:nil];
        return;
    }
    self.isUnsavedRecording = NO;
    _libraryButton.active = YES;
    _libraryButton.symbolName = @"bookmark.fill";
    [self refresh];
    [self toast:@"Saved to Library"];
}

- (void)openInBrowserStudio:(nullable id)sender {
    [self pause];
    if (_videoURL == nil) {
        [self toast:@"No video loaded"];
        return;
    }
    NSString *name = self.isUnsavedRecording ? @"New Recording" : (_savedURL ?: _videoURL).lastPathComponent.stringByDeletingPathExtension;
    NSError *error = nil;
    NSURL *url = [[CSStudioServer sharedServer] createVideoSessionWithURL:_videoURL title:name edit:self.edit error:&error];
    if (url == nil) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not open Browser Studio";
        alert.informativeText = error.localizedDescription ?: @"Local server failed to start.";
        [alert beginSheetModalForWindow:self completionHandler:nil];
        return;
    }
    if (getenv("CS_TEST_MODE") == NULL) {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
    [self toast:@"Opened in Browser Studio"];
}

- (void)saveClicked:(nullable id)sender { [self saveThen:nil]; }

- (void)saveThen:(nullable dispatch_block_t)next {
    if (self.isExporting) {
        return;
    }
    [self pause];
    [self chooseDestinationWithExtension:@"mp4" then:^(NSURL *url) {
        [self exportToURL:url completion:^(BOOL success, NSError *error) {
            if (!success) {
                return;
            }
            self->_savedURL = url;
            self.isUnsavedRecording = NO;
            [self refresh];
            [self toast:[NSString stringWithFormat:@"Saved to %@", url.URLByDeletingLastPathComponent.lastPathComponent]];
            if (next != nil) {
                next();
            }
        }];
    }];
}

- (void)gifClicked:(nullable id)sender {
    if (self.isExporting) {
        return;
    }
    [self pause];
    [self chooseDestinationWithExtension:@"gif" then:^(NSURL *url) {
        [self exportGifToURL:url completion:^(BOOL success, NSError *error) {
            if (success) {
                [self toast:[NSString stringWithFormat:@"GIF saved to %@", url.URLByDeletingLastPathComponent.lastPathComponent]];
            }
        }];
    }];
}

/// Copies always point at a separate file, so closing or editing afterwards cannot break the paste.
- (void)copyClicked:(nullable id)sender {
    if (self.isExporting) {
        return;
    }
    NSURL *folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"Choxieshoot Clipboard"];
    NSURL *url = [folder URLByAppendingPathComponent:[CSPrefs newFileNameWithExtension:@"mp4"]];
    [self exportToURL:url completion:^(BOOL success, NSError *error) {
        if (success) {
            NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
            [pasteboard clearContents];
            [pasteboard writeObjects:@[url]];
            [self toast:@"Video copied"];
        }
    }];
}

- (void)copyFrame:(nullable id)sender {
    NSImage *frame = [VideoEditorEngine frameOfVideoAtURL:_videoURL atTime:_timeline.currentTime edit:self.edit error:nil];
    if (frame == nil) {
        [self toast:@"This frame could not be read"];
        return;
    }
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard writeObjects:@[frame]];
    [self toast:@"Frame copied"];
}

- (void)openVideo:(nullable id)sender {
    [self pause];
    [NSApp activateIgnoringOtherApps:YES];
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[UTTypeMPEG4Movie, UTTypeQuickTimeMovie];
    [panel beginSheetModalForWindow:self completionHandler:^(NSModalResponse response) {
        NSURL *url = panel.URL;
        if (response == NSModalResponseOK && url != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self replaceVideoWith:url]; });
        }
    }];
}

- (void)newRecording:(nullable id)sender {
    [self confirmLosingRecording:^{
        void (^block)(void) = self.onNewRecording;
        self->_confirmedClose = YES;
        [self close];
        if (block != nil) {
            block();
        }
    }];
}

#pragma mark Keyboard

- (void)keyDown:(NSEvent *)event {
    NSEventModifierFlags flags = event.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagOption |
                                                        NSEventModifierFlagControl | NSEventModifierFlagShift);
    if (self.isExporting) {
        if (event.keyCode == 53) {
            [self cancelExport];
        }
        return;
    }
    if (flags == 0 || flags == NSEventModifierFlagShift) {
        NSInteger step = flags == NSEventModifierFlagShift ? 10 : 1;
        switch (event.keyCode) {
            case 53:
                _isCropping ? [self toggleCropMode:nil] : [self performClose:nil];
                return;
            case 36: case 76:
                if (_isCropping) { [self toggleCropMode:nil]; return; }
                break;
            case 49: [self togglePlay:nil]; return;
            case 51: case 117: [self removeOrRestorePiece:nil]; return;
            case 123: [self stepFrames:-step]; return;
            case 124: [self stepFrames:step]; return;
            default: break;
        }
        NSString *key = event.charactersIgnoringModifiers.lowercaseString;
        NSDictionary<NSString *, NSString *> *actions = @{
            @"s": @"splitAtPlayhead:", @"x": @"splitAtPlayhead:", @"c": @"toggleCropMode:", @"r": @"rotateClicked:",
            @"m": @"toggleMute:", @"i": @"trimStartToPlayhead:", @"[": @"trimStartToPlayhead:",
            @"o": @"trimEndToPlayhead:", @"]": @"trimEndToPlayhead:"
        };
        NSString *action = actions[key];
        if (action != nil) {
            [NSApp sendAction:NSSelectorFromString(action) to:self from:nil];
            return;
        }
    }
    [super keyDown:event];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown && (event.modifierFlags & NSEventModifierFlagCommand) &&
        self.attachedSheet == nil && !self.isExporting) {
        BOOL shift = (event.modifierFlags & NSEventModifierFlagShift) != 0;
        NSString *key = event.charactersIgnoringModifiers.lowercaseString;
        NSDictionary<NSString *, NSString *> *actions = shift
            ? @{@"z": @"redo:", @"c": @"copyFrame:"}
            : @{@"z": @"undo:", @"c": @"copyClicked:", @"s": @"saveClicked:", @"l": @"saveToLibrary:", @"g": @"gifClicked:", @"o": @"openVideo:",
                @"n": @"newRecording:", @"b": @"openInBrowserStudio:", @"w": @"performClose:", @"m": @"performMiniaturize:"};
        NSString *action = actions[key];
        if (action != nil) {
            [NSApp sendAction:NSSelectorFromString(action) to:self from:nil];
            return YES;
        }
    }
    return [super performKeyEquivalent:event];
}

#pragma mark Closing

- (void)confirmLosingRecording:(dispatch_block_t)proceed {
    if (!self.isUnsavedRecording) {
        proceed();
        return;
    }
    [self pause];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Save this recording?";
    alert.informativeText = @"It has not been saved yet. If you discard it, it is gone.";
    [alert addButtonWithTitle:@"Save"];
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Discard"];
    [alert beginSheetModalForWindow:self completionHandler:^(NSModalResponse response) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (response == NSAlertFirstButtonReturn) {
                [self saveThen:proceed];
            } else if (response == NSAlertThirdButtonReturn) {
                NSURL *recording = self.videoURL;
                self.isUnsavedRecording = NO;
                proceed();
                [[NSFileManager defaultManager] removeItemAtURL:recording error:nil];
            }
        });
    }];
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    if (_confirmedClose || !self.isUnsavedRecording) {
        return YES;
    }
    [self confirmLosingRecording:^{
        self->_confirmedClose = YES;
        [self close];
    }];
    return NO;
}

- (void)close {
    if (!_closed) {
        _closed = YES;
        [[CSHoverTooltipManager sharedManager] cancelHover];
        [self cancelExport];
        [self detachPlayer];
        [_timeline stopLoading];
        self.onNewRecording = nil;
        void (^block)(VideoPreviewWindow *) = self.onClose;
        self.onClose = nil;
        if (block != nil) {
            block(self);
        }
    }
    [super close];
}

- (void)windowWillMiniaturize:(NSNotification *)notification { [self pause]; }

@end
