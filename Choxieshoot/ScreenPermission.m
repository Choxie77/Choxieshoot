#import "ScreenPermission.h"
#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>
#import <unistd.h>

static NSTimeInterval gCheckedAt = 0;
static BOOL gLastProbe = NO;

static BOOL CGImageHasOpaquePixels(CGImageRef cgImage) {
    if (cgImage == NULL) {
        return NO;
    }
    size_t w = CGImageGetWidth(cgImage);
    size_t h = CGImageGetHeight(cgImage);
    if (w == 0 || h == 0) {
        return NO;
    }
    uint8_t pixels[8 * 8 * 4];
    memset(pixels, 0, sizeof(pixels));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 8, 8, 8, 8 * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (context != NULL) {
        CGContextDrawImage(context, CGRectMake(0, 0, 8, 8), cgImage);
        CGContextRelease(context);
    }
    CGColorSpaceRelease(space);
    for (int i = 0; i < 64; i++) {
        if (pixels[i * 4 + 3] > 16) {
            return YES;
        }
    }
    return NO;
}

@implementation ScreenPermission

+ (BOOL)isGranted {
    return CGPreflightScreenCaptureAccess() || [self probe];
}

+ (void)invalidate { gCheckedAt = 0; }

+ (void)openSettings {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"]];
}

+ (void)request {
    CGRequestScreenCaptureAccess();
    [self openSettings];
    [self invalidate];
}

+ (void)resetEntry {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/tccutil"];
    task.arguments = @[@"reset", @"ScreenCapture", NSBundle.mainBundle.bundleIdentifier ?: @"com.choxieshoot.app"];
    if ([task launchAndReturnError:nil]) {
        [task waitUntilExit];
    }
    [self invalidate];
}

+ (BOOL)probeWindowsInList:(NSArray<NSDictionary *> *)windows
                 onScreen:(BOOL)onScreen
        testedAnyCandidate:(BOOL *)testedAnyCandidate {
    pid_t myPID = getpid();
    for (NSDictionary *window in windows) {
        NSNumber *ownerPID = window[(id)kCGWindowOwnerPID];
        NSNumber *layer = window[(id)kCGWindowLayer];
        NSNumber *alpha = window[(id)kCGWindowAlpha];
        NSNumber *windowIDNum = window[(id)kCGWindowNumber];
        if (ownerPID == nil || ownerPID.intValue == myPID) {
            continue;
        }
        if (layer.intValue != 0 || alpha.doubleValue < 0.05) {
            continue;
        }
        CGRect bounds = CGRectZero;
        NSDictionary *boundsDict = window[(id)kCGWindowBounds];
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)boundsDict, &bounds)) {
            continue;
        }
        if (bounds.size.width < 120 || bounds.size.height < 120) {
            continue;
        }
        if (testedAnyCandidate != NULL) {
            *testedAnyCandidate = YES;
        }

        // First try capturing that window directly by ID (works across Spaces and unoccluded by our launcher).
        if (windowIDNum != nil && windowIDNum.unsignedIntValue != kCGNullWindowID) {
            CGWindowID wid = (CGWindowID)windowIDNum.unsignedIntValue;
            CGRect centerProbe = CGRectMake(CGRectGetMidX(bounds) - 32.0, CGRectGetMidY(bounds) - 32.0, 64.0, 64.0);
            CGImageRef directImg = CGWindowListCreateImage(
                centerProbe,
                kCGWindowListOptionIncludingWindow,
                wid,
                kCGWindowImageBoundsIgnoreFraming | kCGWindowImageNominalResolution);
            if (directImg != NULL) {
                BOOL opaque = CGImageHasOpaquePixels(directImg);
                CGImageRelease(directImg);
                if (opaque) {
                    return YES;
                }
            }
            CGRect cornerProbe = CGRectMake(bounds.origin.x,
                                            bounds.origin.y,
                                            MIN(bounds.size.width, 64.0),
                                            MIN(bounds.size.height, 64.0));
            CGImageRef cornerImg = CGWindowListCreateImage(
                cornerProbe,
                kCGWindowListOptionIncludingWindow,
                wid,
                kCGWindowImageBoundsIgnoreFraming | kCGWindowImageNominalResolution);
            if (cornerImg != NULL) {
                BOOL opaque = CGImageHasOpaquePixels(cornerImg);
                CGImageRelease(cornerImg);
                if (opaque) {
                    return YES;
                }
            }
        }

        if (!onScreen) {
            continue;
        }

        CGRect probes[2] = {
            CGRectMake(bounds.origin.x + 8, bounds.origin.y + 8, 64, 64),
            CGRectMake(CGRectGetMaxX(bounds) - 72, CGRectGetMaxY(bounds) - 72, 64, 64)
        };
        for (int i = 0; i < 2; i++) {
            CGImageRef cgImage = CGWindowListCreateImage(
                probes[i],
                kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements,
                kCGNullWindowID,
                kCGWindowImageNominalResolution);
            if (cgImage == NULL) {
                continue;
            }
            BOOL opaque = CGImageHasOpaquePixels(cgImage);
            CGImageRelease(cgImage);
            if (opaque) {
                return YES;
            }
        }
    }
    return NO;
}

+ (BOOL)probe {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - gCheckedAt < 3.0) {
        return gLastProbe;
    }
    gCheckedAt = now;

    BOOL probeSucceeded = NO;
    @autoreleasepool {
        BOOL testedAnyCandidate = NO;
        // 1. Windows on the current Space.
        NSArray<NSDictionary *> *onScreenWindows = CFBridgingRelease(CGWindowListCopyWindowInfo(
            kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
        probeSucceeded = [self probeWindowsInList:onScreenWindows onScreen:YES testedAnyCandidate:&testedAnyCandidate];

        // 2. An empty Space says nothing, so look at the other ones too.
        if (!probeSucceeded) {
            NSArray<NSDictionary *> *allWindows = CFBridgingRelease(CGWindowListCopyWindowInfo(
                kCGWindowListExcludeDesktopElements, kCGNullWindowID));
            probeSucceeded = [self probeWindowsInList:allWindows onScreen:NO testedAnyCandidate:&testedAnyCandidate];
        }

        // 3. If there are no third-party layer-0 windows open on any Desktop Space, probe
        // the macOS Menu Bar / Dock window (excluding desktop wallpaper) so an empty Desktop
        // is never misdiagnosed as lacking Screen Recording permission.
        if (!probeSucceeded && !testedAnyCandidate) {
            pid_t myPID = getpid();
            for (NSDictionary *window in onScreenWindows) {
                NSNumber *ownerPID = window[(id)kCGWindowOwnerPID];
                NSNumber *windowIDNum = window[(id)kCGWindowNumber];
                if (ownerPID == nil || ownerPID.intValue == myPID || windowIDNum == nil) {
                    continue;
                }
                CGRect bounds = CGRectZero;
                NSDictionary *boundsDict = window[(id)kCGWindowBounds];
                CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)boundsDict, &bounds);
                CGRect sampleRect = CGRectIsEmpty(bounds)
                    ? CGRectNull
                    : CGRectMake(bounds.origin.x, bounds.origin.y, MIN(bounds.size.width, 64.0), MIN(bounds.size.height, 24.0));
                CGImageRef sysImg = CGWindowListCreateImage(
                    sampleRect,
                    kCGWindowListOptionIncludingWindow,
                    (CGWindowID)windowIDNum.unsignedIntValue,
                    kCGWindowImageBoundsIgnoreFraming | kCGWindowImageNominalResolution);
                if (sysImg != NULL) {
                    BOOL opaque = CGImageHasOpaquePixels(sysImg);
                    CGImageRelease(sysImg);
                    if (opaque) {
                        probeSucceeded = YES;
                        break;
                    }
                }
            }
        }
    }

    gLastProbe = probeSucceeded;
    return probeSucceeded;
}

@end
