#import "CSMediaDevices.h"
#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>

@implementation CSMediaDevice
@end

@implementation CSMediaDevices

+ (BOOL)isTestMode {
    return getenv("CS_TEST_MODE") != NULL;
}

+ (NSArray<CSMediaDevice *> *)videoInputDevices {
    if ([self isTestMode]) {
        return @[];
    }
    NSMutableArray<AVCaptureDeviceType> *types = [NSMutableArray arrayWithObject:AVCaptureDeviceTypeBuiltInWideAngleCamera];
    if (@available(macOS 14.0, *)) {
        [types addObject:AVCaptureDeviceTypeExternal];
        [types addObject:AVCaptureDeviceTypeContinuityCamera];
    } else {
        [types addObject:AVCaptureDeviceTypeExternalUnknown];
    }
    AVCaptureDeviceDiscoverySession *session =
        [AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:types
                                                               mediaType:AVMediaTypeVideo
                                                                position:AVCaptureDevicePositionUnspecified];
    NSString *defaultID = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo].uniqueID;
    NSMutableArray<CSMediaDevice *> *result = [NSMutableArray array];
    for (AVCaptureDevice *device in session.devices) {
        if (device.uniqueID.length == 0) {
            continue;
        }
        CSMediaDevice *item = [[CSMediaDevice alloc] init];
        item.uniqueID = device.uniqueID;
        item.name = device.localizedName.length > 0 ? device.localizedName : @"Camera";
        item.isDefault = (defaultID.length > 0 && [device.uniqueID isEqualToString:defaultID]);
        [result addObject:item];
    }
    return result;
}

+ (NSArray<CSMediaDevice *> *)audioInputDevices {
    if ([self isTestMode]) {
        return @[];
    }
    NSArray<AVCaptureDevice *> *devices = [AVCaptureDevice devicesWithMediaType:AVMediaTypeAudio];
    NSString *defaultID = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio].uniqueID;
    NSMutableArray<CSMediaDevice *> *result = [NSMutableArray array];
    for (AVCaptureDevice *device in devices) {
        if (device.uniqueID.length == 0) {
            continue;
        }
        CSMediaDevice *item = [[CSMediaDevice alloc] init];
        item.uniqueID = device.uniqueID;
        item.name = device.localizedName.length > 0 ? device.localizedName : @"Microphone";
        item.isDefault = (defaultID.length > 0 && [device.uniqueID isEqualToString:defaultID]);
        [result addObject:item];
    }
    return result;
}

static BOOL DeviceHasOutputChannels(AudioDeviceID deviceID) {
    AudioObjectPropertyAddress address = {
        kAudioDevicePropertyStreamConfiguration,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMaster
    };
    UInt32 dataSize = 0;
    if (AudioObjectGetPropertyDataSize(deviceID, &address, 0, NULL, &dataSize) != noErr || dataSize == 0) {
        return NO;
    }
    AudioBufferList *list = (AudioBufferList *)malloc(dataSize);
    if (list == NULL) {
        return NO;
    }
    UInt32 channels = 0;
    if (AudioObjectGetPropertyData(deviceID, &address, 0, NULL, &dataSize, list) == noErr) {
        for (UInt32 i = 0; i < list->mNumberBuffers; i++) {
            channels += list->mBuffers[i].mNumberChannels;
        }
    }
    free(list);
    return channels > 0;
}

static NSString * _Nullable CopyDeviceStringProperty(AudioDeviceID deviceID, AudioObjectPropertySelector selector) {
    AudioObjectPropertyAddress address = {
        selector,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMaster
    };
    CFStringRef ref = NULL;
    UInt32 size = sizeof(CFStringRef);
    OSStatus status = AudioObjectGetPropertyData(deviceID, &address, 0, NULL, &size, &ref);
    if (status == noErr && ref != NULL) {
        return CFBridgingRelease(ref);
    }
    return nil;
}

static AudioDeviceID CurrentDefaultOutputDeviceID(void) {
    AudioObjectPropertyAddress address = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMaster
    };
    AudioDeviceID deviceID = kAudioObjectUnknown;
    UInt32 size = sizeof(AudioDeviceID);
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, NULL, &size, &deviceID) != noErr) {
        return kAudioObjectUnknown;
    }
    return deviceID;
}

+ (NSArray<CSMediaDevice *> *)audioOutputDevices {
    if ([self isTestMode]) {
        return @[];
    }
    AudioObjectPropertyAddress address = {
        kAudioHardwarePropertyDevices,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMaster
    };
    UInt32 dataSize = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &address, 0, NULL, &dataSize) != noErr || dataSize == 0) {
        return @[];
    }
    UInt32 count = dataSize / sizeof(AudioDeviceID);
    AudioDeviceID *deviceIDs = (AudioDeviceID *)calloc(count, sizeof(AudioDeviceID));
    if (deviceIDs == NULL) {
        return @[];
    }
    NSMutableArray<CSMediaDevice *> *result = [NSMutableArray array];
    AudioDeviceID defaultID = CurrentDefaultOutputDeviceID();
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, NULL, &dataSize, deviceIDs) == noErr) {
        count = dataSize / sizeof(AudioDeviceID);
        for (UInt32 i = 0; i < count; i++) {
            AudioDeviceID dev = deviceIDs[i];
            if (!DeviceHasOutputChannels(dev)) {
                continue;
            }
            NSString *uid = CopyDeviceStringProperty(dev, kAudioDevicePropertyDeviceUID);
            if (uid.length == 0) {
                continue;
            }
            NSString *name = CopyDeviceStringProperty(dev, kAudioObjectPropertyName);
            CSMediaDevice *item = [[CSMediaDevice alloc] init];
            item.uniqueID = uid;
            item.name = name.length > 0 ? name : @"Output Device";
            item.audioDeviceID = dev;
            item.isDefault = (dev == defaultID);
            [result addObject:item];
        }
    }
    free(deviceIDs);
    return result;
}

+ (nullable NSString *)defaultAudioOutputDeviceUID {
    if ([self isTestMode]) {
        return nil;
    }
    AudioDeviceID defaultID = CurrentDefaultOutputDeviceID();
    if (defaultID == kAudioObjectUnknown) {
        return nil;
    }
    return CopyDeviceStringProperty(defaultID, kAudioDevicePropertyDeviceUID);
}

+ (BOOL)setDefaultAudioOutputDeviceWithUID:(NSString *)uid {
    if ([self isTestMode]) {
        return YES;
    }
    if (uid.length == 0) {
        return NO;
    }
    AudioDeviceID targetID = kAudioObjectUnknown;
    for (CSMediaDevice *device in [self audioOutputDevices]) {
        if ([device.uniqueID isEqualToString:uid]) {
            targetID = device.audioDeviceID;
            break;
        }
    }
    if (targetID == kAudioObjectUnknown) {
        return NO;
    }
    AudioObjectPropertyAddress address = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMaster
    };
    OSStatus status = AudioObjectSetPropertyData(kAudioObjectSystemObject, &address, 0, NULL, sizeof(AudioDeviceID), &targetID);
    return status == noErr;
}

+ (void)requestCameraAccessIfNeeded:(void (^)(BOOL granted))completion {
    if ([self isTestMode]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion != nil) {
                completion(NO);
            }
        });
        return;
    }
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (status == AVAuthorizationStatusAuthorized) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion != nil) {
                completion(YES);
            }
        });
    } else if (status == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion != nil) {
                    completion(granted);
                }
            });
        }];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion != nil) {
                completion(NO);
            }
        });
    }
}

+ (void)openCameraPrivacySettings {
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"];
    if (url != nil) {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
}

@end
