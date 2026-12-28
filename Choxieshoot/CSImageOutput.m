#import "CSImageOutput.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static BOOL ImageHasAlpha(CGImageRef image) {
    CGImageAlphaInfo info = CGImageGetAlphaInfo(image);
    return info != kCGImageAlphaNone &&
           info != kCGImageAlphaNoneSkipFirst &&
           info != kCGImageAlphaNoneSkipLast;
}

static CGImageRef _Nullable CreateProcessedCGImage(CGImageRef source,
                                                   size_t targetW,
                                                   size_t targetH,
                                                   BOOL dropAlpha) {
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (srgb == NULL) {
        return NULL;
    }
    CGBitmapInfo bitmapInfo = dropAlpha
        ? (CGBitmapInfo)kCGImageAlphaNoneSkipLast
        : (CGBitmapInfo)kCGImageAlphaPremultipliedLast;
    CGContextRef ctx = CGBitmapContextCreate(NULL, targetW, targetH, 8, 0, srgb, bitmapInfo);
    CGColorSpaceRelease(srgb);
    if (ctx == NULL) {
        return NULL;
    }
    if (dropAlpha) {
        // Composite transparent areas onto white for clean opaque JPEG/HEIC output.
        CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
        CGContextFillRect(ctx, CGRectMake(0, 0, (CGFloat)targetW, (CGFloat)targetH));
    }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)targetW, (CGFloat)targetH), source);
    CGImageRef result = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return result;
}

@implementation CSImageOutput

+ (nullable NSData *)dataForImage:(NSImage *)image extension:(NSString *)extension {
    return [self dataForImage:image
                    extension:extension
                      quality:[CSPrefs imageQuality]
                    scaleMode:CSImageScaleModeFull
                     optimize:[CSPrefs boolForKey:CSImageOptimizeKey]];
}

+ (nullable NSData *)dataForImage:(NSImage *)image
                        extension:(NSString *)extension
                          quality:(double)quality
                        scaleMode:(CSImageScaleMode)scaleMode
                         optimize:(BOOL)optimize {
    CGImageRef pixels = [image CGImageForProposedRect:NULL context:nil hints:nil];
    if (pixels == NULL || image.size.width < 1.0) {
        return nil;
    }
    NSString *ext = extension.lowercaseString;
    UTType *utType = UTTypePNG;
    BOOL isLossy = NO;
    BOOL dropAlpha = NO;
    if ([ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"]) {
        utType = UTTypeJPEG;
        isLossy = YES;
        dropAlpha = YES;
    } else if ([ext isEqualToString:@"heic"] || [ext isEqualToString:@"heif"]) {
        utType = UTTypeHEIC;
        isLossy = YES;
        dropAlpha = YES;
    }

    size_t srcW = CGImageGetWidth(pixels);
    size_t srcH = CGImageGetHeight(pixels);
    size_t outW = srcW;
    size_t outH = srcH;
    if (scaleMode == CSImageScaleModeStandard1x) {
        size_t ptW = (size_t)MAX(1.0, llround(image.size.width));
        size_t ptH = (size_t)MAX(1.0, llround(image.size.height));
        if (ptW < srcW || ptH < srcH) {
            outW = MIN(ptW, srcW);
            outH = MIN(ptH, srcH);
        }
    } else if (scaleMode == CSImageScaleModeMax1920 || scaleMode == CSImageScaleModeMax1280) {
        size_t maxEdge = (scaleMode == CSImageScaleModeMax1920) ? 1920 : 1280;
        size_t longest = MAX(srcW, srcH);
        if (longest > maxEdge) {
            double ratio = (double)maxEdge / (double)longest;
            outW = (size_t)MAX(1.0, llround((double)srcW * ratio));
            outH = (size_t)MAX(1.0, llround((double)srcH * ratio));
        }
    }

    BOOL needsResize = (outW != srcW || outH != srcH);
    BOOL needsDropAlpha = (dropAlpha && ImageHasAlpha(pixels));
    CGImageRef ownedImage = NULL;
    CGImageRef encodeImage = pixels;
    if (needsResize || needsDropAlpha) {
        ownedImage = CreateProcessedCGImage(pixels, outW, outH, dropAlpha);
        if (ownedImage != NULL) {
            encodeImage = ownedImage;
        }
    }

    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data,
        (__bridge CFStringRef)utType.identifier, 1, NULL);
    if (destination == NULL) {
        if (ownedImage != NULL) CGImageRelease(ownedImage);
        return nil;
    }

    double dpi = MAX(72.0, 72.0 * (double)outW / image.size.width);
    NSMutableDictionary *props = [NSMutableDictionary dictionaryWithDictionary:@{
        (id)kCGImagePropertyDPIWidth: @(dpi),
        (id)kCGImagePropertyDPIHeight: @(dpi)
    }];
    if (isLossy) {
        props[(id)kCGImageDestinationLossyCompressionQuality] = @(MIN(MAX(quality, 0.1), 1.0));
    }
    if (optimize) {
        if (@available(macOS 11.0, *)) {
            props[(id)kCGImageDestinationOptimizeColorForSharing] = @YES;
        }
    }

    CGImageDestinationAddImage(destination, encodeImage, (__bridge CFDictionaryRef)props);
    BOOL ok = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    if (ownedImage != NULL) {
        CGImageRelease(ownedImage);
    }
    return ok && data.length > 0 ? data : nil;
}

+ (BOOL)copyImage:(NSImage *)image {
    NSData *png = [self dataForImage:image
                           extension:@"png"
                             quality:1.0
                           scaleMode:CSImageScaleModeFull
                            optimize:NO];
    if (png == nil) {
        return NO;
    }
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    return [pasteboard setData:png forType:NSPasteboardTypePNG];
}

+ (BOOL)writeImage:(NSImage *)image toURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error {
    CSImageScaleMode scaleMode = (CSImageScaleMode)[CSPrefs integerForKey:CSImageScaleModeKey];
    NSData *data = [self dataForImage:image
                            extension:url.pathExtension
                              quality:[CSPrefs imageQuality]
                            scaleMode:scaleMode
                             optimize:[CSPrefs boolForKey:CSImageOptimizeKey]];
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
