#import "CSImageOutput.h"
#import "ChoxieshootPreferences.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@implementation CSImageOutput

+ (nullable NSData *)dataForImage:(NSImage *)image extension:(NSString *)extension {
    CGImageRef pixels = [image CGImageForProposedRect:NULL context:nil hints:nil];
    if (pixels == NULL || image.size.width < 1.0) {
        return nil;
    }
    BOOL jpeg = [@[@"jpg", @"jpeg"] containsObject:extension.lowercaseString];
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data,
        (__bridge CFStringRef)(jpeg ? UTTypeJPEG : UTTypePNG).identifier, 1, NULL);
    if (destination == NULL) {
        return nil;
    }
    // Retina pictures say so, and open at the size they had on screen.
    double dpi = 72.0 * (double)CGImageGetWidth(pixels) / image.size.width;
    CGImageDestinationAddImage(destination, pixels, (__bridge CFDictionaryRef)@{
        (id)kCGImagePropertyDPIWidth: @(dpi),
        (id)kCGImagePropertyDPIHeight: @(dpi),
        (id)kCGImageDestinationLossyCompressionQuality: @0.9
    });
    BOOL ok = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    return ok ? data : nil;
}

+ (BOOL)copyImage:(NSImage *)image {
    NSData *png = [self dataForImage:image extension:@"png"];
    if (png == nil) {
        return NO;
    }
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    return [pasteboard setData:png forType:NSPasteboardTypePNG];
}

+ (BOOL)writeImage:(NSImage *)image toURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error {
    NSData *data = [self dataForImage:image extension:url.pathExtension];
    if (data == nil) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"Choxieshoot" code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"The picture could not be encoded."}];
        }
        return NO;
    }
    return [data writeToURL:url options:NSDataWritingAtomic error:error];
}

+ (nullable NSURL *)saveToFolder:(NSImage *)image error:(NSError * _Nullable * _Nullable)error {
    NSURL *url = [CSPrefs newFileURLWithExtension:[CSPrefs imageExtension]];
    return [self writeImage:image toURL:url error:error] ? url : nil;
}

@end
