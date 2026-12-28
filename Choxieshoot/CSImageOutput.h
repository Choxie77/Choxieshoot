#import <Cocoa/Cocoa.h>
#import "ChoxieshootPreferences.h"

NS_ASSUME_NONNULL_BEGIN

/// Turns a finished picture into clipboard contents or a file, with format, compression,
/// resolution scaling, and sRGB/metadata sharing optimization.
@interface CSImageOutput : NSObject

/// `extension` is "jpg", "png", or "heic". Uses saved quality & optimization prefs (full scale).
+ (nullable NSData *)dataForImage:(NSImage *)image extension:(NSString *)extension;

/// Full control over format, lossy compression quality (0.1–1.0), resolution scaling, and optimization.
+ (nullable NSData *)dataForImage:(NSImage *)image
                        extension:(NSString *)extension
                          quality:(double)quality
                        scaleMode:(CSImageScaleMode)scaleMode
                         optimize:(BOOL)optimize;

/// Copies full-resolution PNG to the general pasteboard for maximum app compatibility.
+ (BOOL)copyImage:(NSImage *)image;

/// Writes to `url` using the extension's format and saved quality/resolution/optimization prefs.
+ (BOOL)writeImage:(NSImage *)image toURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;

/// Writes to the save folder in the chosen format. Returns where it went.
+ (nullable NSURL *)saveToFolder:(NSImage *)image error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
