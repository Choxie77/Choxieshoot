#import "ChoxieshootPreferences.h"

NSString *const CSAppearanceKey = @"CSAppearance";
NSString *const CSShowLauncherKey = @"CSShowLauncher";
NSString *const CSShowMenuBarIconKey = @"CSShowMenuBarIcon";
NSString *const CSShowDockIconKey = @"CSShowDockIcon";

NSString *const CSLibraryRetentionDaysKey = @"CSLibraryRetentionDays";
NSString *const CSClipboardEnabledKey = @"CSClipboardEnabled";
NSString *const CSClipboardRetentionMinutesKey = @"CSClipboardRetentionMinutes";
NSString *const CSClipboardMaxItemsKey = @"CSClipboardMaxItems";
NSString *const CSClipboardImagesOnlyKey = @"CSClipboardImagesOnly";

NSString *const CSAfterCaptureKey = @"CSAfterCapture";
NSString *const CSCloseAfterCopyKey = @"CSCloseAfterCopy";
NSString *const CSKeepOnTopKey = @"CSKeepOnTop";
NSString *const CSShowThumbnailKey = @"CSShowThumbnail";
NSString *const CSAskWhereToSaveKey = @"CSAskWhereToSave";
NSString *const CSSaveFolderKey = @"CSSaveFolder";
NSString *const CSImageFormatKey = @"CSImageFormat";
NSString *const CSImageQualityKey = @"CSImageQuality";
NSString *const CSImageScaleModeKey = @"CSImageScaleMode";
NSString *const CSImageOptimizeKey = @"CSImageOptimize";
NSString *const CSPlaySoundKey = @"CSPlaySound";
NSString *const CSDelaySecondsKey = @"CSDelaySeconds";
NSString *const CSLastAreaKey = @"CSLastArea";

NSString *const CSRecordMicrophoneKey = @"CSRecordMicrophone";
NSString *const CSRecordSystemAudioKey = @"CSRecordSystemAudio";
NSString *const CSVideoCountdownKey = @"CSVideoCountdown";
NSString *const CSVideoFPSKey = @"CSVideoFPS";
NSString *const CSVideoHEVCKey = @"CSVideoHEVC";
NSString *const CSVideoMotionBlurKey = @"CSVideoMotionBlur";
NSString *const CSVideoRecordCursorKey = @"CSVideoRecordCursor";
NSString *const CSVideoCursorMotionBlurKey = @"CSVideoCursorMotionBlur";
NSString *const CSRecordCameraKey = @"CSRecordCamera";
NSString *const CSCameraDeviceIDKey = @"CSCameraDeviceID";
NSString *const CSMicrophoneDeviceIDKey = @"CSMicrophoneDeviceID";
NSString *const CSFaceCamSizeKey = @"CSFaceCamSize";
NSString *const CSFaceCamShapeKey = @"CSFaceCamShape";
NSString *const CSFaceCamBorderKey = @"CSFaceCamBorder";
NSString *const CSFaceCamMirroredKey = @"CSFaceCamMirrored";
NSString *const CSFaceCamZoomKey = @"CSFaceCamZoom";
NSString *const CSFaceCamPositionKey = @"CSFaceCamPosition";

NSString *const CSCreatorFaceCamMicKey = @"CSCreatorFaceCamMic";
NSString *const CSCreatorFaceCamResolutionKey = @"CSCreatorFaceCamResolution";
NSString *const CSCreatorFaceCamPreviewKey = @"CSCreatorFaceCamPreview";

NSString *const CSOCRFormatModeKey = @"CSOCRFormatMode";
NSString *const CSOCRAutoCopyKey = @"CSOCRAutoCopy";
NSString *const CSOCRCloseAfterCopyKey = @"CSOCRCloseAfterCopy";

@implementation CSPrefs

+ (void)initialize {
    if (self != [CSPrefs class]) {
        return;
    }
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        CSAppearanceKey: @(CSAppearanceDark),
        CSShowLauncherKey: @YES,
        CSShowMenuBarIconKey: @YES,
        CSShowDockIconKey: @NO,
        CSLibraryRetentionDaysKey: @30,
        CSClipboardEnabledKey: @YES,
        CSClipboardRetentionMinutesKey: @1440,
        CSClipboardMaxItemsKey: @25,
        CSClipboardImagesOnlyKey: @NO,
        CSAfterCaptureKey: @(CSAfterCaptureEdit),
        CSCloseAfterCopyKey: @NO,
        CSKeepOnTopKey: @YES,
        CSShowThumbnailKey: @YES,
        CSAskWhereToSaveKey: @YES,
        CSImageFormatKey: @(CSImageFormatJPEG),
        CSImageQualityKey: @85,
        CSImageScaleModeKey: @(CSImageScaleModeFull),
        CSImageOptimizeKey: @YES,
        CSPlaySoundKey: @NO,
        CSDelaySecondsKey: @3,
        CSRecordMicrophoneKey: @NO,
        CSRecordSystemAudioKey: @NO,
        CSVideoCountdownKey: @0,
        CSVideoFPSKey: @60,
        CSVideoHEVCKey: @NO,
        CSVideoMotionBlurKey: @0,
        CSVideoRecordCursorKey: @YES,
        CSVideoCursorMotionBlurKey: @YES,
        CSRecordCameraKey: @NO,
        CSCameraDeviceIDKey: @"",
        CSMicrophoneDeviceIDKey: @"",
        CSFaceCamSizeKey: @200,
        CSFaceCamShapeKey: @0,
        CSFaceCamBorderKey: @1,
        CSFaceCamMirroredKey: @YES,
        CSFaceCamZoomKey: @1.0,
        CSFaceCamPositionKey: @"",
        CSCreatorFaceCamMicKey: @YES,
        CSCreatorFaceCamResolutionKey: @1,
        CSCreatorFaceCamPreviewKey: @YES,
        CSOCRFormatModeKey: @0,
        CSOCRAutoCopyKey: @YES,
        CSOCRCloseAfterCopyKey: @NO
    }];
}

+ (BOOL)boolForKey:(NSString *)key {
    return [[NSUserDefaults standardUserDefaults] boolForKey:key];
}

+ (NSInteger)integerForKey:(NSString *)key {
    return [[NSUserDefaults standardUserDefaults] integerForKey:key];
}

+ (double)doubleForKey:(NSString *)key {
    return [[NSUserDefaults standardUserDefaults] doubleForKey:key];
}

+ (nullable NSString *)stringForKey:(NSString *)key {
    return [[NSUserDefaults standardUserDefaults] stringForKey:key];
}

+ (void)setBool:(BOOL)value forKey:(NSString *)key {
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:key];
}

+ (void)setInteger:(NSInteger)value forKey:(NSString *)key {
    [[NSUserDefaults standardUserDefaults] setInteger:value forKey:key];
}

+ (void)setDouble:(double)value forKey:(NSString *)key {
    [[NSUserDefaults standardUserDefaults] setDouble:value forKey:key];
}

+ (void)setString:(nullable NSString *)value forKey:(NSString *)key {
    if (value != nil) {
        [[NSUserDefaults standardUserDefaults] setObject:value forKey:key];
    } else {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:key];
    }
}

+ (NSURL *)saveFolder {
    NSString *path = [[NSUserDefaults standardUserDefaults] stringForKey:CSSaveFolderKey];
    BOOL isDirectory = NO;
    if (path.length > 0 &&
        [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDirectory] && isDirectory) {
        return [NSURL fileURLWithPath:path isDirectory:YES];
    }
    NSURL *desktop = [[NSFileManager defaultManager] URLsForDirectory:NSDesktopDirectory
                                                            inDomains:NSUserDomainMask].firstObject;
    return desktop ?: [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
}

+ (void)setSaveFolder:(NSURL *)url {
    [[NSUserDefaults standardUserDefaults] setObject:url.path forKey:CSSaveFolderKey];
}

+ (NSString *)newFileNameWithExtension:(NSString *)extension {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd 'at' HH.mm.ss";
    return [NSString stringWithFormat:@"Choxieshoot %@.%@", [formatter stringFromDate:[NSDate date]], extension];
}

+ (NSURL *)newFileURLWithExtension:(NSString *)extension {
    NSURL *folder = [self saveFolder];
    NSString *name = [self newFileNameWithExtension:extension];
    NSURL *url = [folder URLByAppendingPathComponent:name];
    for (NSInteger n = 2; [[NSFileManager defaultManager] fileExistsAtPath:url.path]; n++) {
        NSString *numbered = [NSString stringWithFormat:@"%@ %ld.%@", name.stringByDeletingPathExtension, (long)n, extension];
        url = [folder URLByAppendingPathComponent:numbered];
    }
    return url;
}

+ (NSString *)imageExtension {
    switch ([self integerForKey:CSImageFormatKey]) {
        case CSImageFormatPNG: return @"png";
        case CSImageFormatHEIC: return @"heic";
        case CSImageFormatJPEG:
        default: return @"jpg";
    }
}

+ (double)imageQuality {
    NSInteger q = [self integerForKey:CSImageQualityKey];
    q = MIN(MAX(q, 10), 100);
    return (double)q / 100.0;
}

@end
