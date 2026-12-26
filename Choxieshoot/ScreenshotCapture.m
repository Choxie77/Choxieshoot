#import "ScreenshotCapture.h"
#import <CoreGraphics/CoreGraphics.h>
#import <unistd.h>

static CGRect CGRectsFromAppKitRect(NSRect nsRect) {
    // CGWindowListCreateImage expects global display coordinates:
    // origin at the top-left of the main display, y growing downwards.
    NSScreen *primary = [NSScreen screens].firstObject;
    if (primary == nil) {
        return NSRectToCGRect(nsRect);
    }
    CGFloat primaryHeight = primary.frame.size.height;
    CGFloat cgY = primaryHeight - NSMaxY(nsRect);
    return CGRectMake(NSMinX(nsRect), cgY, NSWidth(nsRect), NSHeight(nsRect));
}

static NSImage * _Nullable CaptureCGRect(CGRect cgRect, CGWindowID belowWindowID) {
    if (cgRect.size.width < 1.0 || cgRect.size.height < 1.0) {
        return nil;
    }
    CGWindowListOption listOption = (belowWindowID != kCGNullWindowID)
        ? kCGWindowListOptionOnScreenBelowWindow
        : kCGWindowListOptionOnScreenOnly;
    CGImageRef image = CGWindowListCreateImage(
        cgRect,
        listOption,
        belowWindowID,
        kCGWindowImageBestResolution | kCGWindowImageBoundsIgnoreFraming
    );
    if (image == NULL && belowWindowID != kCGNullWindowID) {
        image = CGWindowListCreateImage(
            cgRect,
            kCGWindowListOptionOnScreenOnly,
            kCGNullWindowID,
            kCGWindowImageBestResolution | kCGWindowImageBoundsIgnoreFraming
        );
    }
    if (image == NULL) {
        return nil;
    }
    NSImage *result = [[NSImage alloc] initWithCGImage:image size:cgRect.size];
    CGImageRelease(image);
    return result;
}

NSImage * _Nullable CaptureScreenRectBelowWindow(NSRect screenRect, CGWindowID belowWindowID) {
    return CaptureCGRect(CGRectsFromAppKitRect(screenRect), belowWindowID);
}

NSImage * _Nullable CaptureScreenRect(NSRect screenRect) {
    return CaptureScreenRectBelowWindow(screenRect, kCGNullWindowID);
}

NSImage * _Nullable CaptureMainScreen(void) {
    NSScreen *mainScreen = [NSScreen mainScreen];
    if (mainScreen == nil) {
        return nil;
    }
    return CaptureScreenRect(mainScreen.frame);
}

CGImageRef _Nullable CaptureDisplayFrozenExcludingSelf(NSScreen *screen) {
    if (screen == nil) {
        return NULL;
    }
    CGRect cgRect = CGRectsFromAppKitRect(screen.frame);
    if (cgRect.size.width < 1.0 || cgRect.size.height < 1.0) {
        return NULL;
    }

    pid_t myPID = getpid();
    CFArrayRef windowList = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
    CGImageRef image = NULL;

    if (windowList != NULL) {
        NSArray<NSDictionary *> *windows = (__bridge NSArray<NSDictionary *> *)windowList;
        CFMutableArrayRef windowIDs = CFArrayCreateMutable(kCFAllocatorDefault, (CFIndex)windows.count, NULL);
        if (windowIDs != NULL) {
            for (NSDictionary *info in windows) {
                NSNumber *ownerPID = info[(id)kCGWindowOwnerPID];
                NSNumber *winID = info[(id)kCGWindowNumber];
                if (ownerPID != nil && ownerPID.intValue == myPID) {
                    continue;
                }
                if (winID != nil && winID.unsignedIntValue != kCGNullWindowID) {
                    uintptr_t wid = (uintptr_t)winID.unsignedIntValue;
                    CFArrayAppendValue(windowIDs, (const void *)wid);
                }
            }
            if (CFArrayGetCount(windowIDs) > 0) {
                image = CGWindowListCreateImageFromArray(
                    cgRect,
                    windowIDs,
                    kCGWindowImageBestResolution | kCGWindowImageBoundsIgnoreFraming
                );
            }
            CFRelease(windowIDs);
        }
        CFRelease(windowList);
    }

    if (image == NULL) {
        image = CGWindowListCreateImage(
            cgRect,
            kCGWindowListOptionOnScreenOnly,
            kCGNullWindowID,
            kCGWindowImageBestResolution | kCGWindowImageBoundsIgnoreFraming
        );
    }
    return image;
}

NSImage * _Nullable CropTightNSImageFromFrozenImages(NSDictionary<NSValue *, id> *frozenImagesByScreenRect,
                                                     NSRect cropScreenRect) {
    if (frozenImagesByScreenRect.count == 0 ||
        cropScreenRect.size.width < 1.0 ||
        cropScreenRect.size.height < 1.0) {
        return nil;
    }

    CGFloat targetScale = 1.0;
    for (NSValue *rectVal in frozenImagesByScreenRect) {
        NSRect screenFrame = rectVal.rectValue;
        if (!NSIntersectsRect(screenFrame, cropScreenRect)) {
            continue;
        }
        CGImageRef cg = (__bridge CGImageRef)frozenImagesByScreenRect[rectVal];
        if (cg != NULL && NSWidth(screenFrame) > 0.0) {
            CGFloat s = (CGFloat)CGImageGetWidth(cg) / NSWidth(screenFrame);
            if (s > targetScale) {
                targetScale = s;
            }
        }
    }

    size_t pixelW = (size_t)MAX(1, llround(NSWidth(cropScreenRect) * targetScale));
    size_t pixelH = (size_t)MAX(1, llround(NSHeight(cropScreenRect) * targetScale));

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (colorSpace == NULL) {
        return nil;
    }
    CGContextRef ctx = CGBitmapContextCreate(
        NULL,
        pixelW,
        pixelH,
        8,
        0,
        colorSpace,
        (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | (CGBitmapInfo)kCGBitmapByteOrder32Little
    );
    CGColorSpaceRelease(colorSpace);
    if (ctx == NULL) {
        return nil;
    }

    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextScaleCTM(ctx, (CGFloat)pixelW / NSWidth(cropScreenRect), (CGFloat)pixelH / NSHeight(cropScreenRect));
    CGContextTranslateCTM(ctx, -cropScreenRect.origin.x, -cropScreenRect.origin.y);

    BOOL drewAny = NO;
    for (NSValue *rectVal in frozenImagesByScreenRect) {
        NSRect screenFrame = rectVal.rectValue;
        NSRect intersect = NSIntersectionRect(cropScreenRect, screenFrame);
        if (NSIsEmptyRect(intersect)) {
            continue;
        }
        CGImageRef cg = (__bridge CGImageRef)frozenImagesByScreenRect[rectVal];
        if (cg == NULL) {
            continue;
        }
        size_t imgW = CGImageGetWidth(cg);
        size_t imgH = CGImageGetHeight(cg);
        if (imgW == 0 || imgH == 0 || NSWidth(screenFrame) <= 0.0 || NSHeight(screenFrame) <= 0.0) {
            continue;
        }

        CGFloat scaleX = (CGFloat)imgW / NSWidth(screenFrame);
        CGFloat scaleY = (CGFloat)imgH / NSHeight(screenFrame);
        CGFloat relX = NSMinX(intersect) - NSMinX(screenFrame);
        CGFloat relYFromTop = NSMaxY(screenFrame) - NSMaxY(intersect);

        NSInteger subX = MAX(0, (NSInteger)floor(relX * scaleX));
        NSInteger subY = MAX(0, (NSInteger)floor(relYFromTop * scaleY));
        NSInteger subMaxX = MIN((NSInteger)imgW, (NSInteger)ceil((relX + NSWidth(intersect)) * scaleX));
        NSInteger subMaxY = MIN((NSInteger)imgH, (NSInteger)ceil((relYFromTop + NSHeight(intersect)) * scaleY));
        if (subMaxX <= subX || subMaxY <= subY) {
            continue;
        }

        CGRect subRect = CGRectMake((CGFloat)subX, (CGFloat)subY,
                                    (CGFloat)(subMaxX - subX), (CGFloat)(subMaxY - subY));
        CGImageRef subCG = CGImageCreateWithImageInRect(cg, subRect);
        if (subCG != NULL) {
            CGFloat actualX = NSMinX(screenFrame) + (CGFloat)subX / scaleX;
            CGFloat actualMaxY = NSMaxY(screenFrame) - (CGFloat)subY / scaleY;
            CGFloat actualW = (CGFloat)(subMaxX - subX) / scaleX;
            CGFloat actualH = (CGFloat)(subMaxY - subY) / scaleY;
            CGContextDrawImage(ctx, CGRectMake(actualX, actualMaxY - actualH, actualW, actualH), subCG);
            CGImageRelease(subCG);
            drewAny = YES;
        }
    }

    NSImage *result = nil;
    if (drewAny) {
        CGImageRef tightCG = CGBitmapContextCreateImage(ctx);
        if (tightCG != NULL) {
            result = [[NSImage alloc] initWithCGImage:tightCG size:cropScreenRect.size];
            CGImageRelease(tightCG);
        }
    }
    CGContextRelease(ctx);
    return result;
}
