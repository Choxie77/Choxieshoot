#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Small card in the corner of the screen. It never takes focus from the app you are in.
@interface CSNotice : NSObject

/// Text only. Goes away by itself.
+ (void)showMessage:(NSString *)message;

/// A thumbnail that can be clicked to edit, or dragged into another app as a file.
+ (void)showImage:(NSImage *)image message:(NSString *)message fileURL:(nullable NSURL *)fileURL onOpen:(dispatch_block_t)onOpen;

+ (void)dismiss;

@end

NS_ASSUME_NONNULL_END
