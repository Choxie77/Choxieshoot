#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Turns a finished picture into clipboard contents or a file, at full pixel resolution.
@interface CSImageOutput : NSObject

/// `extension` is "png" or "jpg".
+ (nullable NSData *)dataForImage:(NSImage *)image extension:(NSString *)extension;
+ (BOOL)copyImage:(NSImage *)image;
+ (BOOL)writeImage:(NSImage *)image toURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
/// Writes to the save folder in the chosen format. Returns where it went.
+ (nullable NSURL *)saveToFolder:(NSImage *)image error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
