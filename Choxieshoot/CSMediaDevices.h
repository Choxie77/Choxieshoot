#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CSMediaDevice : NSObject
@property (nonatomic, copy) NSString *uniqueID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) UInt32 audioDeviceID;
@property (nonatomic) BOOL isDefault;
@end

/// Discovers cameras, microphones, and audio output devices using AVFoundation and CoreAudio.
/// Returns empty lists and performs no TCC prompts when CS_TEST_MODE is set.
@interface CSMediaDevices : NSObject

+ (NSArray<CSMediaDevice *> *)videoInputDevices;
+ (NSArray<CSMediaDevice *> *)audioInputDevices;
+ (NSArray<CSMediaDevice *> *)audioOutputDevices;

+ (nullable NSString *)defaultAudioOutputDeviceUID;
+ (BOOL)setDefaultAudioOutputDeviceWithUID:(NSString *)uid;

+ (void)requestCameraAccessIfNeeded:(void (^)(BOOL granted))completion;
+ (void)openCameraPrivacySettings;

@end

NS_ASSUME_NONNULL_END
