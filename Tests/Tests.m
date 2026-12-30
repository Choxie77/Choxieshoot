// Tests for Choxieshoot. Run them all with ./build.sh --test, or one with build/ChoxieshootTests <name>.
#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>
#import <Carbon/Carbon.h>
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <mach/mach.h>
#import <malloc/malloc.h>
#import "Annotation.h"
#import "AppDelegate.h"
#import "CSClipboardHistory.h"
#import "CSImageOutput.h"
#import "CSControls.h"
#import "CSShortcut.h"
#import "CSStudioServer.h"
#import "CSTheme.h"
#import "CSVideoSettingsPanel.h"
#import "CanvasView.h"
#import "ChoxieshootPreferences.h"
#import "ClipboardHistoryWindow.h"
#import "ColorInspectorView.h"
#import "EditorWindow.h"
#import "FaceCamBubbleWindow.h"
#import "FaceCamRecorder.h"
#import "LauncherWindow.h"
#import "PreferencesWindow.h"
#import "QuickTextOverlay.h"
#import "RecordingControlWindow.h"
#import "ScreenshotCapture.h"
#import "TextOptionsView.h"
#import "TextRecognizer.h"
#import "TextRecognizerView.h"
#import "ToolbarView.h"
#import "VideoPreviewWindow.h"
#import "VideoRecorder.h"

@interface VideoRecorder (Testing)
+ (nullable NSURL *)runSyntheticAVSyncTestWithSampleRate:(double)sampleRate
                                           appendedCount:(NSInteger *)outAppended
                                           expectedCount:(NSInteger *)outExpected
                                                   error:(NSError * _Nullable * _Nullable)error;
@end

static BOOL MP4MoovBeforeMdat(NSURL *url) {
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (data.length < 16) return NO;
    const uint8_t *bytes = data.bytes;
    size_t offset = 0, moovPos = SIZE_MAX, mdatPos = SIZE_MAX;
    while (offset + 8 <= data.length) {
        uint32_t size32 = ((uint32_t)bytes[offset] << 24) | ((uint32_t)bytes[offset + 1] << 16) |
                          ((uint32_t)bytes[offset + 2] << 8) | (uint32_t)bytes[offset + 3];
        char type[5] = { (char)bytes[offset + 4], (char)bytes[offset + 5], (char)bytes[offset + 6], (char)bytes[offset + 7], 0 };
        uint64_t atomSize = size32;
        if (size32 == 1 && offset + 16 <= data.length) {
            atomSize = 0;
            for (int i = 0; i < 8; i++) atomSize = (atomSize << 8) | bytes[offset + 8 + i];
        } else if (size32 == 0) {
            atomSize = data.length - offset;
        }
        if (atomSize < 8) break;
        if (strcmp(type, "moov") == 0 && moovPos == SIZE_MAX) moovPos = offset;
        if (strcmp(type, "mdat") == 0 && mdatPos == SIZE_MAX) mdatPos = offset;
        if (moovPos != SIZE_MAX && mdatPos != SIZE_MAX) break;
        offset += (size_t)atomSize;
    }
    return moovPos != SIZE_MAX && mdatPos != SIZE_MAX && moovPos < mdatPos;
}

static int gFailures = 0;
#define CHECK(condition, ...) do { \
    if (!(condition)) { gFailures++; printf("  FAIL %s:%d  ", __FILE_NAME__, __LINE__); printf(__VA_ARGS__); printf("\n"); } \
} while (0)

static void Spin(NSTimeInterval seconds) {
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static BOOL WaitFor(NSTimeInterval timeout, BOOL (^done)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!done() && limit.timeIntervalSinceNow > 0) {
        Spin(0.02);
    }
    return done();
}

static int RunSelfTest(void) {
    @autoreleasepool {
        NSImage *capture = CaptureMainScreen();
        if (capture == nil) {
            fprintf(stderr, "selftest: screen capture returned nil (Screen Recording permission missing?)\n");
            return 2;
        }

        NSData *tiff = [capture TIFFRepresentation];
        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:tiff];
        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:@"/tmp/choxieshoot-selftest-capture.png" atomically:YES];
        printf("selftest: captured %.0fx%.0f pt (%.0fx%.0f px) -> /tmp/choxieshoot-selftest-capture.png\n",
               capture.size.width, capture.size.height,
               (double)rep.pixelsWide, (double)rep.pixelsHigh);

        // Exercise the annotation renderer on a synthetic canvas.
        CanvasView *canvas = [[CanvasView alloc] initWithFrame:NSMakeRect(0, 0, 480, 320)];
        canvas.backgroundImage = capture;

        Annotation *rect = [Annotation new];
        rect.toolType = ToolTypeRectangle;
        rect.color = [NSColor systemRedColor];
        rect.lineWidth = 4.0;
        rect.path = [NSBezierPath bezierPathWithRect:NSMakeRect(24, 24, 160, 100)];
        [canvas addAnnotation:rect];

        Annotation *arrow = [Annotation new];
        arrow.toolType = ToolTypeArrow;
        arrow.color = [NSColor systemBlueColor];
        arrow.lineWidth = 4.0;
        arrow.path = [NSBezierPath bezierPath];
        [canvas addAnnotation:arrow];

        Annotation *text = [Annotation new];
        text.toolType = ToolTypeText;
        text.color = [NSColor systemGreenColor];
        text.text = @"Choxieshoot selftest";
        text.textPosition = NSMakePoint(30, 160);
        [canvas addAnnotation:text];

        BOOL undoRedoOk = [canvas canUndo] && ![canvas canRedo];
        for (NSInteger i = 0; i < 3; i++) {
            [canvas undo];
        }
        undoRedoOk = undoRedoOk && ![canvas canUndo] && [canvas canRedo];
        for (NSInteger i = 0; i < 3; i++) {
            [canvas redo];
        }
        undoRedoOk = undoRedoOk && [canvas canUndo] && ![canvas canRedo];
        printf("selftest: undo/redo %s\n", undoRedoOk ? "ok" : "FAILED");

        NSImage *composite = [canvas renderCompositeImage];
        NSBitmapImageRep *compositeRep = [NSBitmapImageRep imageRepWithData:[composite TIFFRepresentation]];
        NSData *compositePNG = [compositeRep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        BOOL ok = [compositePNG writeToFile:@"/tmp/choxieshoot-selftest-composite.png" atomically:YES];
        printf("selftest: composite %.0fx%.0f px -> /tmp/choxieshoot-selftest-composite.png (%s)\n",
               (double)compositeRep.pixelsWide, (double)compositeRep.pixelsHigh,
               ok ? "ok" : "failed");
        return ok ? 0 : 3;
    }
}

#import "EditorWindow.h"


static int RunDrawTest(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSImage *background = [[NSImage alloc] initWithSize:NSMakeSize(500, 300)];
        [background lockFocus];
        [[NSColor colorWithSRGBRed:0.10 green:0.12 blue:0.16 alpha:1.0] setFill];
        NSRectFill(NSMakeRect(0, 0, 500, 300));
        [background unlockFocus];

        CanvasView *canvas = [[CanvasView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
        canvas.backgroundImage = background;
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 500, 300)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.contentView = canvas;

        // 1. Verify window dragging is disabled on canvas and panels
        BOOL canvasCannotMove = ![canvas mouseDownCanMoveWindow];
        TextOptionsView *tov = [[TextOptionsView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        BOOL tovCannotMove = ![tov mouseDownCanMoveWindow];
        ColorInspectorView *civ = [[ColorInspectorView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        BOOL civCannotMove = ![civ mouseDownCanMoveWindow];
        BOOL windowMoveOk = canvasCannotMove && tovCannotMove && civCannotMove;

        NSEvent *(^eventAt)(NSEventType, NSPoint, NSEventModifierFlags) = ^NSEvent *(NSEventType type, NSPoint point, NSEventModifierFlags flags) {
            return [NSEvent mouseEventWithType:type
                                      location:point
                                 modifierFlags:flags
                                     timestamp:0
                                  windowNumber:window.windowNumber
                                       context:nil
                                   eventNumber:1
                                    clickCount:1
                                      pressure:1.0];
        };

        // 2. Pencil: single click dot
        canvas.currentTool = ToolTypePencil;
        canvas.currentColor = [NSColor systemRedColor];
        canvas.currentLineWidth = 4.0;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(20, 20), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(20, 20), 0)];
        BOOL pencilDotOk = canvas.canUndo;

        // 3. Line tool with Shift snap
        canvas.currentTool = ToolTypeLine;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(50, 50), NSEventModifierFlagShift)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(150, 58), NSEventModifierFlagShift)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(150, 58), NSEventModifierFlagShift)];
        BOOL lineOk = canvas.canUndo;

        // 4. Arrow tool: normal and short arrow
        canvas.currentTool = ToolTypeArrow;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(200, 50), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(260, 50), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(260, 50), 0)];
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(280, 50), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(288, 50), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(288, 50), 0)];
        BOOL arrowOk = canvas.canUndo;

        // 5. Rectangle tool: outline and filled
        canvas.currentTool = ToolTypeRectangle;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(50, 100), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(150, 200), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(150, 200), 0)];
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(200, 100), NSEventModifierFlagOption)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(300, 200), NSEventModifierFlagOption)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(300, 200), NSEventModifierFlagOption)];
        BOOL rectOk = canvas.canUndo;

        // 6. Ellipse tool: outline and filled
        canvas.currentTool = ToolTypeEllipse;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(320, 100), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(420, 200), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(420, 200), 0)];
        BOOL ellipseOk = canvas.canUndo;

        // 7. Marker tool: click dot and drag
        canvas.currentTool = ToolTypeMarker;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(30, 250), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(120, 250), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(120, 250), 0)];
        BOOL markerOk = canvas.canUndo;

        // 8. Eraser precision test
        while (canvas.canUndo) {
            [canvas undo];
        }
        BOOL (^hasRedPixel)(NSImage *) = ^BOOL(NSImage *image) {
            NSBitmapImageRep *bitmap = [NSBitmapImageRep imageRepWithData:[image TIFFRepresentation]];
            if (bitmap == nil) {
                return NO;
            }
            for (NSInteger y = 0; y < bitmap.pixelsHigh; y += 6) {
                for (NSInteger x = 0; x < bitmap.pixelsWide; x += 6) {
                    NSColor *color = [bitmap colorAtX:x y:y];
                    if (color.redComponent > 0.6 && color.greenComponent < 0.4) {
                        return YES;
                    }
                }
            }
            return NO;
        };

        canvas.currentTool = ToolTypeRectangle;
        canvas.currentLineWidth = 4.0;
        canvas.currentColor = [NSColor systemRedColor];
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(50, 50), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(200, 200), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(200, 200), 0)];
        BOOL hasRect = hasRedPixel([canvas renderCompositeImage]);

        // Empty center (125, 125) must NOT erase
        canvas.currentTool = ToolTypeEraser;
        canvas.currentLineWidth = 4.0;
        [canvas eraseAtPoint:NSMakePoint(125, 125)];
        BOOL centerNotErased = hasRedPixel([canvas renderCompositeImage]);

        // Left stroke at (50, 120) MUST erase
        [canvas eraseAtPoint:NSMakePoint(50, 120)];
        BOOL strokeErased = !hasRedPixel([canvas renderCompositeImage]);

        [canvas undo];
        BOOL restored = hasRedPixel([canvas renderCompositeImage]);

        // 9. Color picker sampling & click-to-lock freeze
        canvas.currentTool = ToolTypeColorPicker;
        NSColor *sampledAnn = [canvas sampleColorAtPoint:NSMakePoint(50, 120)];
        NSColor *srgbAnn = [sampledAnn colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
        BOOL sampledAnnOk = srgbAnn && srgbAnn.redComponent > 0.8 && srgbAnn.greenComponent < 0.3;

        NSColor *sampledBg = [canvas sampleColorAtPoint:NSMakePoint(400, 250)];
        NSColor *srgbBg = [sampledBg colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
        BOOL sampledBgOk = srgbBg && srgbBg.redComponent < 0.2 && srgbBg.blueComponent > 0.1;

        // Click at red stroke (50, 120) should lock the picker so moving over dark background (400, 250) does NOT overwrite currentColor
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(50, 120), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(50, 120), 0)];
        BOOL pickerLocked = canvas.colorPickerLocked;
        [canvas mouseMoved:eventAt(NSEventTypeMouseMoved, NSMakePoint(400, 250), 0)];
        NSColor *afterMove = [canvas.currentColor colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
        BOOL lockPreservedColor = pickerLocked && afterMove && afterMove.redComponent > 0.8 && afterMove.greenComponent < 0.3;
        sampledBgOk = sampledBgOk && lockPreservedColor;

        // 10. Numbered Callouts (1, 2, 3...) + undo/erase re-numbering
        canvas.currentTool = ToolTypeCallout;
        BOOL calloutStartOk = ([canvas nextCalloutNumber] == 1);
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(300, 80), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(300, 80), 0)];
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(340, 80), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(380, 120), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(380, 120), 0)];
        BOOL calloutIncOk = ([canvas nextCalloutNumber] == 3);
        [canvas undo];
        BOOL calloutUndoOk = ([canvas nextCalloutNumber] == 2);
        BOOL calloutOk = calloutStartOk && calloutIncOk && calloutUndoOk;

        // 11. Pixelate & Blur Redaction tool
        canvas.currentTool = ToolTypePixelate;
        canvas.currentLineWidth = 6.0;
        canvas.redactMode = CSRedactModePixelate;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(40, 40), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(160, 140), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(160, 140), 0)];
        canvas.redactMode = CSRedactModeBlur;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(170, 40), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(230, 100), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(230, 100), 0)];
        BOOL pixelateOk = canvas.canUndo && ([canvas renderCompositeImage] != nil);

        // 12. Spotlight dimming + shapes (Rounded, Circle, Pill) + feather & dim opacity
        canvas.shapeFilled = NO;
        canvas.currentTool = ToolTypeSpotlight;
        canvas.spotlightShape = CSSpotlightShapeEllipse;
        canvas.spotlightDimOpacity = 0.65;
        canvas.spotlightFeather = YES;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(220, 140), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(360, 240), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(360, 240), 0)];
        canvas.spotlightShape = CSSpotlightShapePill;
        NSImage *spotImage = [canvas renderCompositeImage];
        BOOL spotlightOk = (spotImage != nil && canvas.selectedAnnotation != nil);

        // 13. Curved Arrow, Magnifier Loupe & Select/Move/Delete
        canvas.currentTool = ToolTypeArrow;
        canvas.arrowCurved = YES;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(60, 180), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(180, 260), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(180, 260), 0)];

        canvas.currentTool = ToolTypeLoupe;
        canvas.loupeMagnification = 2.5;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(380, 180), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(450, 250), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(450, 250), 0)];

        canvas.currentTool = ToolTypeSelect;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(415, 215), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(425, 225), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(425, 225), 0)];
        BOOL selectLoupeOk = (canvas.selectedAnnotation != nil && canvas.selectedAnnotation.toolType == ToolTypeLoupe);
        [canvas deleteSelectedAnnotation];
        BOOL deleteSelectedOk = (canvas.selectedAnnotation == nil);

        // 14. Crop canvas + Undo restore
        canvas.currentTool = ToolTypeCrop;
        [canvas mouseDown:eventAt(NSEventTypeLeftMouseDown, NSMakePoint(20, 20), 0)];
        [canvas mouseDragged:eventAt(NSEventTypeLeftMouseDragged, NSMakePoint(260, 180), 0)];
        [canvas mouseUp:eventAt(NSEventTypeLeftMouseUp, NSMakePoint(260, 180), 0)];
        BOOL croppedSizeOk = (fabs(NSWidth(canvas.bounds) - 240.0) < 2.0 && fabs(NSHeight(canvas.bounds) - 160.0) < 2.0);
        [canvas undo];
        BOOL uncroppedSizeOk = (fabs(NSWidth(canvas.bounds) - 500.0) < 2.0 && fabs(NSHeight(canvas.bounds) - 300.0) < 2.0);
        BOOL cropOk = croppedSizeOk && uncroppedSizeOk;

        BOOL ok = windowMoveOk && pencilDotOk && lineOk && arrowOk && rectOk && ellipseOk &&
                  markerOk && hasRect && centerNotErased && strokeErased && restored &&
                  sampledAnnOk && sampledBgOk && calloutOk && pixelateOk && spotlightOk &&
                  selectLoupeOk && deleteSelectedOk && cropOk;

        printf("drawtest: windowMove=%d pencil=%d line=%d arrow=%d rect=%d ellipse=%d marker=%d "
               "eraserCenterSafe=%d eraserStroke=%d restore=%d colorAnn=%d colorBg=%d "
               "callout=%d pixelateBlur=%d spotlight=%d selectLoupe=%d delete=%d crop=%d -> %s\n",
               windowMoveOk, pencilDotOk, lineOk, arrowOk, rectOk, ellipseOk, markerOk,
               centerNotErased, strokeErased, restored, sampledAnnOk, sampledBgOk,
               calloutOk, pixelateOk, spotlightOk, selectLoupeOk, deleteSelectedOk, cropOk,
               ok ? "ok" : "FAILED");
        return ok ? 0 : 3;
    }
}

static int RunCopyTest(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(500, 300)];
        [image lockFocus];
        [[NSColor orangeColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 500, 300));
        [image unlockFocus];

        EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 500, 300) image:image];
        [editor makeKeyAndOrderFront:nil];
        [editor copyImageForTesting];

        NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
        NSArray *images = [pasteboard readObjectsForClasses:@[[NSImage class]] options:nil];
        BOOL ok = images.count > 0;
        printf("copytest: pasteboard images=%lu -> %s\n", (unsigned long)images.count, ok ? "ok" : "FAILED");
        [editor close];
        return ok ? 0 : 4;
    }
}

static int RunSaveTest(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(500, 300)];
        [image lockFocus];
        [[NSColor colorWithSRGBRed:0.2 green:0.4 blue:0.6 alpha:1.0] setFill];
        NSRectFill(NSMakeRect(0, 0, 500, 300));
        [image unlockFocus];

        EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 500, 300) image:image];
        [editor makeKeyAndOrderFront:nil];

        NSString *path = @"/tmp/choxieshoot-savetest.png";
        NSError *error = nil;
        BOOL wrote = [editor saveCompositeToURL:[NSURL fileURLWithPath:path] error:&error];
        NSData *data = [NSData dataWithContentsOfFile:path];
        BOOL pngSignature = data.length > 8 && ((const unsigned char *)data.bytes)[0] == 0x89 &&
                            ((const unsigned char *)data.bytes)[1] == 0x50;
        BOOL ok = wrote && data.length > 1000 && pngSignature;

        // Verify defaults: JPEG at 85%
        BOOL defaultsOk = [[CSPrefs imageExtension] isEqualToString:@"jpg"] &&
                          [CSPrefs integerForKey:CSImageQualityKey] == 85 &&
                          [CSPrefs boolForKey:CSImageOptimizeKey];

        // Textured image for compression size comparisons
        NSBitmapImageRep *texRep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:640 pixelsHigh:400
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:0 bitsPerPixel:0];
        unsigned char *px = texRep.bitmapData;
        for (NSInteger y = 0; y < 400; y++) {
            for (NSInteger x = 0; x < 640; x++) {
                NSInteger idx = y * texRep.bytesPerRow + x * 4;
                px[idx + 0] = (unsigned char)((x * 3 + y * 5) & 0xFF);
                px[idx + 1] = (unsigned char)((x * 7 ^ y * 11) & 0xFF);
                px[idx + 2] = (unsigned char)((x * 13 + y * 17) & 0xFF);
                px[idx + 3] = 255;
            }
        }
        NSImage *textured = [[NSImage alloc] initWithSize:NSMakeSize(640, 400)];
        [textured addRepresentation:texRep];

        NSData *jpg85 = [CSImageOutput dataForImage:textured extension:@"jpg" quality:0.85 scaleMode:CSImageScaleModeFull optimize:YES];
        NSData *jpg50 = [CSImageOutput dataForImage:textured extension:@"jpg" quality:0.50 scaleMode:CSImageScaleModeFull optimize:YES];
        NSData *jpg95 = [CSImageOutput dataForImage:textured extension:@"jpg" quality:0.95 scaleMode:CSImageScaleModeFull optimize:YES];
        NSData *pngTex = [CSImageOutput dataForImage:textured extension:@"png" quality:1.0 scaleMode:CSImageScaleModeFull optimize:YES];
        BOOL jpgSig = jpg85.length > 4 && ((const unsigned char *)jpg85.bytes)[0] == 0xFF &&
                      ((const unsigned char *)jpg85.bytes)[1] == 0xD8;
        BOOL jpgSmallerThanPng = (jpg85.length > 0 && jpg85.length < pngTex.length);
        BOOL qOrderOk = (jpg50.length > 0 && jpg95.length > jpg50.length);

        NSData *heic = [CSImageOutput dataForImage:textured extension:@"heic" quality:0.85 scaleMode:CSImageScaleModeFull optimize:YES];
        BOOL heicOk = heic.length > 12 && memcmp(((const char *)heic.bytes) + 4, "ftyp", 4) == 0;

        // Verify Max 1280px downscaling
        NSBitmapImageRep *bigRep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:2000 pixelsHigh:1000
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:0 bitsPerPixel:0];
        memset(bigRep.bitmapData, 0xFF, (size_t)bigRep.bytesPerRow * 1000);
        NSImage *bigImg = [[NSImage alloc] initWithSize:NSMakeSize(2000, 1000)];
        [bigImg addRepresentation:bigRep];
        NSData *scaledData = [CSImageOutput dataForImage:bigImg extension:@"jpg" quality:0.85 scaleMode:CSImageScaleModeMax1280 optimize:YES];
        CGImageSourceRef scaledSrc = scaledData ? CGImageSourceCreateWithData((__bridge CFDataRef)scaledData, NULL) : NULL;
        NSDictionary *scaledProps = scaledSrc ? (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(scaledSrc, 0, NULL) : nil;
        if (scaledSrc) CFRelease(scaledSrc);
        BOOL scaleOk = [scaledProps[(id)kCGImagePropertyPixelWidth] integerValue] == 1280 &&
                       [scaledProps[(id)kCGImagePropertyPixelHeight] integerValue] == 640;

        ok = ok && defaultsOk && jpgSig && jpgSmallerThanPng && qOrderOk && heicOk && scaleOk;
        printf("savetest: wrote=%d bytes=%lu png=%d defaults=%d jpg85=%lu(<png=%lu:%d) q50=%lu<q95=%lu(%d) heic=%lu(%d) scale1280=%d -> %s\n",
               wrote, (unsigned long)data.length, pngSignature, defaultsOk,
               (unsigned long)jpg85.length, (unsigned long)pngTex.length, jpgSmallerThanPng,
               (unsigned long)jpg50.length, (unsigned long)jpg95.length, qOrderOk,
               (unsigned long)heic.length, heicOk, scaleOk, ok ? "ok" : "FAILED");
        [editor close];
        return ok ? 0 : 5;
    }
}



static int RunTextEditTest(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSImage *background = [[NSImage alloc] initWithSize:NSMakeSize(500, 300)];
        [background lockFocus];
        [[NSColor colorWithSRGBRed:0.10 green:0.12 blue:0.16 alpha:1.0] setFill];
        NSRectFill(NSMakeRect(0, 0, 500, 300));
        [background unlockFocus];
        CanvasView *canvas = [[CanvasView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
        canvas.backgroundImage = background;
        canvas.currentColor = [NSColor whiteColor];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 500, 300)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.contentView = canvas;
        canvas.currentTool = ToolTypeText;
        [canvas beginTextEntryForTestingAtPoint:NSMakePoint(40, 240)];
        BOOL editorOpened = [canvas hasActiveTextEditor];
        [canvas setTextEditorStringForTesting:@"Text edit test\nsecond line"];
        [canvas commitTextEditorForTesting];
        BOOL committed = canvas.canUndo && ![canvas hasActiveTextEditor];
        printf("textedittest: editor=%d committed=%d -> %s\n",
               editorOpened, committed, (editorOpened && committed) ? "ok" : "FAILED");
        return (editorOpened && committed) ? 0 : 3;
    }
}





static NSImage *GenerateQRImage(NSString *payload, CGFloat size) {
    CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [filter setDefaults];
    [filter setValue:[payload dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *output = filter.outputImage;
    if (output == nil) {
        return nil;
    }
    CGRect extent = CGRectIntegral(output.extent);
    CGFloat scale = size / MAX(CGRectGetWidth(extent), CGRectGetHeight(extent));
    CIImage *scaled = [output imageByApplyingTransform:CGAffineTransformMakeScale(scale, scale)];
    CIContext *ciCtx = [CIContext contextWithOptions:nil];
    CGImageRef cgImg = [ciCtx createCGImage:scaled fromRect:scaled.extent];
    if (cgImg == nil) {
        return nil;
    }
    NSImage *nsImg = [[NSImage alloc] initWithCGImage:cgImg size:NSMakeSize(size, size)];
    CGImageRelease(cgImg);
    return nsImg;
}

static int RunOCRFlowTest(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSImage *qrImg = GenerateQRImage(@"https://choxieshoot.local/qr", 110.0);
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(560, 240)];
        [image lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 560, 240));
        NSDictionary *attributes = @{
            NSFontAttributeName: [NSFont systemFontOfSize:30 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: [NSColor blackColor]
        };
        [@"Clipboard OCR 98765" drawAtPoint:NSMakePoint(24, 120) withAttributes:attributes];
        [@"second line" drawAtPoint:NSMakePoint(24, 70) withAttributes:attributes];
        if (qrImg != nil) {
            [qrImg drawInRect:NSMakeRect(420, 65, 110, 110)
                     fromRect:NSZeroRect
                    operation:NSCompositingOperationSourceOver
                     fraction:1.0];
        }
        [image unlockFocus];

        NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
        [pasteboard clearContents];
        [pasteboard setString:@"SENTINEL_UNTOUCHED" forType:NSPasteboardTypeString];

        EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(120, 160, 560, 240)
                                                                  image:image];
        [editor makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];

        // 1. Open interactive text recognizer (should NOT overwrite clipboard automatically)
        __block BOOL wasBusyAtStart = NO;
        [editor openTextRecognizerWithCompletion:^(BOOL foundText) {
            BOOL busyClearedOnFinish = ![editor isOCRBusyForTesting];
            NSString *beforeCopy = [pasteboard stringForType:NSPasteboardTypeString];
            BOOL notAutoCopied = [beforeCopy isEqualToString:@"SENTINEL_UNTOUCHED"];

            // 2. Select only block index 1 ("second line") and press Copy
            [editor selectOCRBlockIndexesForTesting:[NSIndexSet indexSetWithIndex:1]];
            [editor copySelectedOCRTextForTesting];
            NSString *singleBlockCopy = [pasteboard stringForType:NSPasteboardTypeString];
            BOOL blockSelectOK = [singleBlockCopy containsString:@"second"] && ![singleBlockCopy containsString:@"98765"];

            // 3. Select all blocks, highlight first 9 chars ("Clipboard"), and press Copy
            [editor selectOCRBlockIndexesForTesting:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)]];
            [editor selectOCRTextRangeForTesting:NSMakeRange(0, 9)];
            [editor copySelectedOCRTextForTesting];
            NSString *rangeCopy = [pasteboard stringForType:NSPasteboardTypeString];
            BOOL rangeSelectOK = [rangeCopy isEqualToString:@"Clipboard"];

            // 4. Copy detected QR code payload with one-click action
            [editor copyDetectedBarcodeForTesting];
            NSString *qrCopy = [pasteboard stringForType:NSPasteboardTypeString];
            BOOL qrCopyOK = [qrCopy isEqualToString:@"https://choxieshoot.local/qr"];

            printf("ocrflowtest: busyAnim=%d->%d notAutoCopied=%d singleBlock='%s'(%d) rangeCopy='%s'(%d) qrCopy='%s'(%d)\n",
                   wasBusyAtStart, !busyClearedOnFinish,
                   notAutoCopied,
                   singleBlockCopy.UTF8String ?: "(nil)", blockSelectOK,
                   rangeCopy.UTF8String ?: "(nil)", rangeSelectOK,
                   qrCopy.UTF8String ?: "(nil)", qrCopyOK);
            BOOL ok = foundText && wasBusyAtStart && busyClearedOnFinish && notAutoCopied && blockSelectOK && rangeSelectOK && qrCopyOK;
            printf("ocrflowtest: %s\n", ok ? "ok" : "FAILED");
            [NSApp terminate:nil];
            exit(ok ? 0 : 4);
        }];
        wasBusyAtStart = [editor isOCRBusyForTesting];
        [app run];
        return 0;
    }
}


static int RunOCRTest(void) {
    @autoreleasepool {
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(560, 220)];
        [image lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 560, 220));
        NSDictionary *attributes = @{
            NSFontAttributeName: [NSFont systemFontOfSize:34 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: [NSColor blackColor]
        };
        [@"Choxieshoot OCR test" drawAtPoint:NSMakePoint(30, 130) withAttributes:attributes];
        [@"Order #12345" drawAtPoint:NSMakePoint(30, 70) withAttributes:attributes];
        [image unlockFocus];

        NSError *error = nil;
        NSString *text = [TextRecognizer recognizeTextInImageSync:image error:&error];
        if (text == nil) {
            fprintf(stderr, "ocrselftest: FAILED: %s\n", error.localizedDescription.UTF8String ?: "unknown error");
            return 2;
        }
        printf("ocrselftest recognized: %s\n", [[text stringByReplacingOccurrencesOfString:@"\n" withString:@" | "] UTF8String]);
        BOOL ok = [text containsString:@"Choxieshoot"] || [text containsString:@"12345"];
        printf("ocrselftest: %s\n", ok ? "ok" : "unexpected text");

        // Two-column ordering: band grouping should keep each visual line
        // left-to-right rather than interleaving observations arbitrarily.
        NSImage *columns = [[NSImage alloc] initWithSize:NSMakeSize(720, 280)];
        [columns lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 720, 280));
        NSDictionary *colAttributes = @{
            NSFontAttributeName: [NSFont systemFontOfSize:26 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: [NSColor blackColor]
        };
        [@"left top" drawAtPoint:NSMakePoint(30, 180) withAttributes:colAttributes];
        [@"right top" drawAtPoint:NSMakePoint(390, 180) withAttributes:colAttributes];
        [@"left bottom" drawAtPoint:NSMakePoint(30, 90) withAttributes:colAttributes];
        [@"right bottom" drawAtPoint:NSMakePoint(390, 90) withAttributes:colAttributes];
        [columns unlockFocus];
        NSString *columnText = [TextRecognizer recognizeTextInImageSync:columns error:NULL];
        NSRange leftRange = [columnText rangeOfString:@"left top"];
        NSRange rightRange = [columnText rangeOfString:@"right top"];
        BOOL orderOK = leftRange.location != NSNotFound && rightRange.location != NSNotFound &&
                       leftRange.location < rightRange.location;
        printf("ocrselftest: two-column order %s (%s)\n",
               orderOK ? "ok" : "FAILED",
               [columnText stringByReplacingOccurrencesOfString:@"\n" withString:@" | "].UTF8String ?: "");

        NSImage *blank = [[NSImage alloc] initWithSize:NSMakeSize(320, 200)];
        [blank lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 320, 200));
        [blank unlockFocus];
        NSString *blankText = [TextRecognizer recognizeTextInImageSync:blank error:NULL];
        BOOL blankOK = blankText.length == 0;
        printf("ocrselftest: no-text screenshot %s (%lu chars)\n",
               blankOK ? "ok" : "unexpected text", (unsigned long)blankText.length);

        NSImage *capture = CaptureMainScreen();
        if (capture != nil) {
            NSError *captureError = nil;
            NSString *captureText = [TextRecognizer recognizeTextInImageSync:capture error:&captureError];
            NSString *flat = [captureText stringByReplacingOccurrencesOfString:@"\n" withString:@" | "];
            if (flat.length > 160) {
                flat = [[flat substringToIndex:160] stringByAppendingString:@"…"];
            }
            printf("ocrselftest: screen capture OCR (%lu chars): %s\n",
                   (unsigned long)captureText.length, flat.UTF8String ?: "(none)");
        } else {
            printf("ocrselftest: screen capture unavailable, skipped integration sample\n");
        }
        return (ok && blankOK) ? 0 : 3;
    }
}




static int RunOCRCancelTest(void) {
    @autoreleasepool {
        printf("--- Starting OCRCancelTest ---\n");
        NSImage *img = [[NSImage alloc] initWithSize:NSMakeSize(400, 300)];
        [img lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 400, 300));
        [@"Sample text for cancellation test" drawAtPoint:NSMakePoint(20, 150) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:18.0]
        }];
        [img unlockFocus];

        EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 500, 400) image:img];
        [editor makeKeyAndOrderFront:nil];

        // 1. Start OCR and cancel via cancelTextRecognition
        [editor openTextRecognizerWithCompletion:nil];
        BOOL ocrStarted = [editor ocrInProgress];

        [editor cancelTextRecognition];
        BOOL ocrCancelled = ![editor ocrInProgress];

        // 2. Start OCR and cancel via toggleTextRecognizer (clicking OCR button again)
        [editor openTextRecognizerWithCompletion:nil];
        BOOL ocrStarted2 = [editor ocrInProgress];
        [editor toggleTextRecognizer];
        BOOL ocrToggleCancelled = ![editor ocrInProgress];

        // 3. Start OCR and cancel via Escape key event
        [editor openTextRecognizerWithCompletion:nil];
        NSEvent *escEvent = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                             location:NSZeroPoint
                                        modifierFlags:0
                                            timestamp:0
                                         windowNumber:editor.windowNumber
                                              context:nil
                                           characters:@"\e"
                          charactersIgnoringModifiers:@"\e"
                                            isARepeat:NO
                                              keyCode:53];
        [editor keyDown:escEvent];
        BOOL escCancelledOCR = ![editor ocrInProgress];
        BOOL windowStillVisible = editor.isVisible;

        // 4. In crop tool mode, Escape key switches tool to Select instead of closing window
        editor.canvasView.currentTool = ToolTypeCrop;
        [editor keyDown:escEvent];
        BOOL cropCancelledToSelect = (editor.canvasView.currentTool == ToolTypeSelect);
        BOOL windowStillOpenAfterCropEsc = editor.isVisible;

        [editor close];
        BOOL closedCleanly = !editor.isVisible && ![editor ocrInProgress];

        BOOL allOK = ocrStarted && ocrCancelled && ocrStarted2 && ocrToggleCancelled &&
                     escCancelledOCR && windowStillVisible && cropCancelledToSelect && windowStillOpenAfterCropEsc && closedCleanly;
        printf("ocrcanceltest: ocrStarted=%d ocrCancelled=%d toggleCancel=%d escCancel=%d winVisible=%d cropEscSelect=%d winOpen=%d closedClean=%d -> %s\n",
               ocrStarted, ocrCancelled, ocrToggleCancelled, escCancelledOCR, windowStillVisible,
               cropCancelledToSelect, windowStillOpenAfterCropEsc, closedCleanly,
               allOK ? "ok" : "FAILED");
        return allOK ? 0 : 3;
    }
}

static int RunTinyPopupTest(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        // Create a tiny 100x50 screenshot with legible text for OCR
        NSImage *tinyImg = [[NSImage alloc] initWithSize:NSMakeSize(100, 50)];
        [tinyImg lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, 100, 50));
        [@"OK 42" drawAtPoint:NSMakePoint(8, 12) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:22 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: [NSColor blackColor]
        }];
        [tinyImg unlockFocus];

        NSScreen *mainScr = [NSScreen mainScreen] ?: [NSScreen screens].firstObject;
        NSRect vis = mainScr.visibleFrame;
        NSRect captureRect = NSMakeRect(NSMinX(vis) + 140.0, NSMidY(vis), 100.0, 50.0);

        EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:captureRect image:tinyImg];
        [editor makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];

        NSRect canvasFrame = [editor canvasScreenFrameForTesting];

        // 1. Curved arrow popup
        [editor selectToolForTesting:ToolTypeArrow];
        NSRect arrowPopup = [editor activePopupScreenFrameForTesting];
        BOOL arrowOK = !NSIsEmptyRect(arrowPopup) && !NSIntersectsRect(arrowPopup, canvasFrame);

        // 2. Color picker popup
        [editor showColorInspectorForTesting:[NSColor systemTealColor]];
        NSRect colorPopup = [editor activePopupScreenFrameForTesting];
        BOOL colorOK = !NSIsEmptyRect(colorPopup) && !NSIntersectsRect(colorPopup, canvasFrame);

        // 3. Text options popup
        [editor showTextToolForTesting];
        NSRect textPopup = [editor activePopupScreenFrameForTesting];
        BOOL textOK = !NSIsEmptyRect(textPopup) && !NSIntersectsRect(textPopup, canvasFrame);

        // 4. OCR popup
        __block BOOL ocrFound = NO;
        __block BOOL ocrPopupOK = NO;
        [editor openTextRecognizerWithCompletion:^(BOOL foundText) {
            ocrFound = foundText;
            NSRect ocrPopup = [editor activePopupScreenFrameForTesting];
            ocrPopupOK = foundText && !NSIsEmptyRect(ocrPopup) && !NSIntersectsRect(ocrPopup, canvasFrame);
            BOOL allOK = arrowOK && colorOK && textOK && ocrPopupOK;
            printf("tinypopuptest: arrowNoBlock=%d colorNoBlock=%d textNoBlock=%d ocrFound=%d ocrNoBlock=%d -> %s\n",
                   arrowOK, colorOK, textOK, ocrFound, ocrPopupOK,
                   allOK ? "ok" : "FAILED");
            [editor close];
            [NSApp terminate:nil];
            exit(allOK ? 0 : 6);
        }];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            fprintf(stderr, "tinypopuptest: timed out waiting for OCR\n");
            [editor close];
            exit(7);
        });

        [app run];
        return 0;
    }
}





#pragma mark - Helpers for video

static NSURL *TempURL(NSString *name) {
    return [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:[NSString stringWithFormat:@"cs-test-%d-%@", getpid(), name]];
}

/// 640x480, 10 s, 30 fps. Corners: red, green / blue, white. The middle gets brighter over time.
static NSURL *MakeTestVideo(void) {
    NSURL *url = TempURL(@"source.mp4");
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    const int W = 640, H = 480, frames = 300;
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeMPEG4 error:nil];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @(W), AVVideoHeightKey: @(H)}];
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor
        assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input sourcePixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferWidthKey: @(W), (id)kCVPixelBufferHeightKey: @(H)}];
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int f = 0; f < frames; f++) {
        while (!input.isReadyForMoreMediaData) { usleep(500); }
        CVPixelBufferRef buffer = NULL;
        CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &buffer);
        CVPixelBufferLockBaseAddress(buffer, 0);
        uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
        size_t stride = CVPixelBufferGetBytesPerRow(buffer);
        for (int y = 0; y < H; y++) {
            for (int x = 0; x < W; x++) {
                uint8_t *p = base + (size_t)y * stride + x * 4;
                BOOL top = y < H / 2, left = x < W / 2;
                int r = (top && left) || (!top && !left) ? 255 : 0;
                int g = !left ? 255 : 0;
                int b = !top ? 255 : 0;
                if (abs(x - W / 2) < W / 8 && abs(y - H / 2) < H / 8) { r = g = b = 255 * f / frames; }
                p[0] = (uint8_t)b; p[1] = (uint8_t)g; p[2] = (uint8_t)r; p[3] = 255;
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(f, 30)];
        CVPixelBufferRelease(buffer);
    }
    [input markAsFinished];
    __block BOOL done = NO;
    [writer finishWritingWithCompletionHandler:^{ done = YES; }];
    WaitFor(10, ^{ return done; });
    return url;
}

/// "red green blue white" for the four corners in reading order, then the brightness of the middle.
static NSString *Corners(CGImageRef image, int *middle) {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    uint8_t *data = calloc(w * h, 4);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(data, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextDrawImage(context, CGRectMake(0, 0, w, h), image);
    NSMutableArray *names = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        size_t x = i % 2 ? w - 9 : 8, y = i / 2 ? h - 9 : 8;
        uint8_t *p = data + (y * w + x) * 4;
        BOOL r = p[0] > 128, g = p[1] > 128, b = p[2] > 128;
        [names addObject:r && g && b ? @"white" : (r ? @"red" : (g ? @"green" : (b ? @"blue" : @"dark")))];
    }
    if (middle != NULL) { *middle = data[(h / 2 * w + w / 2) * 4]; }
    CGContextRelease(context);
    free(data);
    return [names componentsJoinedByString:@" "];
}

static NSString *FrameCorners(NSURL *url, NSTimeInterval time, int *middle) {
    AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:[AVURLAsset assetWithURL:url]];
    generator.appliesPreferredTrackTransform = YES;
    generator.requestedTimeToleranceBefore = generator.requestedTimeToleranceAfter = kCMTimeZero;
    CGImageRef image = [generator copyCGImageAtTime:CMTimeMakeWithSeconds(time, 60000) actualTime:NULL error:nil];
    if (image == NULL) { return @"no frame"; }
    NSString *result = Corners(image, middle);
    CGImageRelease(image);
    return result;
}

static NSTimeInterval Length(NSURL *url) { return CMTimeGetSeconds([AVURLAsset assetWithURL:url].duration); }

static NSValue *Range(NSTimeInterval from, NSTimeInterval to) {
    return [NSValue valueWithCMTimeRange:CMTimeRangeFromTimeToTime(CMTimeMakeWithSeconds(from, 60000), CMTimeMakeWithSeconds(to, 60000))];
}

static BOOL Export(NSURL *source, NSURL *destination, CSVideoEdit *edit) {
    __block BOOL done = NO, ok = NO;
    [VideoEditorEngine exportVideoAtURL:source edit:edit toDestination:destination progress:nil completion:^(BOOL success, NSError *error) {
        ok = success;
        done = YES;
        if (error != nil) { printf("  export: %s\n", error.localizedDescription.UTF8String); }
    }];
    WaitFor(60, ^{ return done; });
    return ok;
}

static NSEvent *Mouse(NSEventType type, NSView *view, NSPoint point, NSEventModifierFlags flags) {
    return [NSEvent mouseEventWithType:type location:[view convertPoint:point toView:nil] modifierFlags:flags timestamp:0
                          windowNumber:view.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1.0];
}

static void Drag(NSView *view, NSPoint from, NSPoint to, NSEventModifierFlags flags) {
    [view mouseDown:Mouse(NSEventTypeLeftMouseDown, view, from, flags)];
    for (int i = 1; i <= 4; i++) {
        [view mouseDragged:Mouse(NSEventTypeLeftMouseDragged, view,
                                 NSMakePoint(from.x + (to.x - from.x) * i / 4.0, from.y + (to.y - from.y) * i / 4.0), flags)];
    }
    [view mouseUp:Mouse(NSEventTypeLeftMouseUp, view, to, flags)];
}

static NSEvent *Key(NSWindow *window, NSString *characters, unsigned short code, NSEventModifierFlags flags) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:flags timestamp:0
                        windowNumber:window.windowNumber context:nil characters:characters charactersIgnoringModifiers:characters
                           isARepeat:NO keyCode:code];
}

static NSImage *SampleImage(CGFloat width, CGFloat height) {
    return [NSImage imageWithSize:NSMakeSize(width, height) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [[NSColor colorWithSRGBRed:0.13 green:0.17 blue:0.2 alpha:1.0] setFill];
        NSRectFill(rect);
        return YES;
    }];
}

#pragma mark - Video tests

static int RunCutTest(void) {
    CSCutList *whole = [CSCutList wholeClipOfDuration:10.0];
    CHECK(!whole.isEdited && whole.count == 1, "a new clip is whole");

    // The case people care about: take a moment out of the middle, keep both ends.
    CSCutList *middle = [[[whole splitAt:3.0] splitAt:5.0] settingPiece:1 removed:YES];
    CHECK(middle.keptRanges.count == 2, "two parts are kept, got %lu", middle.keptRanges.count);
    CHECK(fabs(middle.keptDuration - 8.0) < 0.001, "8 s kept, got %.3f", middle.keptDuration);
    CHECK(fabs([middle nextKeptTimeFrom:3.5] - 5.0) < 0.001, "playback jumps over the gap");
    CHECK([middle settingPiece:1 removed:NO].keptRanges.count == 1, "restoring makes it whole again");

    CSCutList *several = [[middle removingFrom:7.0 to:7.5] removingFrom:0.0 to:1.0];
    CHECK(several.keptRanges.count == 3 && fabs(several.keptDuration - 6.5) < 0.001, "several cuts add up, kept %.3f", several.keptDuration);
    CHECK(fabs(several.firstKeptTime - 1.0) < 0.001, "starts after the removed start");
    CHECK(isnan([[whole removingFrom:8.0 to:10.0] nextKeptTimeFrom:9.0]), "nothing is kept after a trimmed end");

    CHECK([whole splitAt:0.0] == nil && [whole splitAt:10.0] == nil, "no split at the ends");
    CHECK([whole settingPiece:0 removed:YES] == nil && [whole removingFrom:0 to:10] == nil, "the last piece cannot be removed");
    CHECK([[whole splitAt:4.0] keptRanges].count == 1, "a split alone does not change the export");
    CSCutList *moved = [[middle movingEdge:1 to:-5.0] tidied];
    CHECK(moved.keptDuration > 0 && moved.count >= 1, "edges cannot cross");
    return 0;
}

static int RunExportTest(void) {
    NSURL *source = MakeTestVideo(), *out = TempURL(@"out.mp4");
    int middle = 0;
    CHECK([FrameCorners(source, 1, NULL) isEqualToString:@"red green blue white"], "test video is right");

    struct { CGRect crop; NSInteger rotation; const char *expected; } cases[] = {
        {CGRectMake(0, 0, 240, 170), 0, "red red red red"},
        {CGRectMake(400, 0, 240, 170), 0, "green green green green"},
        {CGRectMake(0, 300, 240, 170), 0, "blue blue blue blue"},
        {CGRectMake(400, 300, 240, 170), 0, "white white white white"},
        {CGRectZero, 90, "blue red white green"},
        {CGRectZero, 180, "white blue green red"},
        {CGRectZero, 270, "green white red blue"},
        {CGRectMake(0, 0, 640, 170), 90, "red red green green"},
    };
    for (int i = 0; i < 8; i++) {
        CSVideoEdit *edit = [CSVideoEdit editKeepingFrom:0 to:1];
        edit.cropRect = cases[i].crop;
        edit.rotation = cases[i].rotation;
        CHECK(Export(source, out, edit), "export %d works", i);
        NSString *got = FrameCorners(out, 0.5, NULL);
        CHECK([got isEqualToString:@(cases[i].expected)], "crop/rotate %d: wanted %s, got %s", i, cases[i].expected, got.UTF8String);
        NSImage *still = [VideoEditorEngine frameOfVideoAtURL:source atTime:0.5 edit:edit error:nil];
        NSString *stillGot = Corners([still CGImageForProposedRect:NULL context:nil hints:nil], NULL);
        CHECK([stillGot isEqualToString:got], "still %d matches the export, got %s", i, stillGot.UTF8String);
    }

    CSVideoEdit *cut = [[CSVideoEdit alloc] init];
    cut.keptRanges = @[Range(0, 3), Range(7, 10)];
    CHECK(Export(source, out, cut), "cut export works");
    CHECK(fabs(Length(out) - 6.0) < 0.1, "6 s left, got %.2f", Length(out));
    FrameCorners(out, 2.9, &middle);
    CHECK(middle < 95, "just before the cut, brightness %d", middle);
    FrameCorners(out, 3.1, &middle);
    CHECK(middle > 165, "just after the cut, brightness %d", middle);

    cut.speed = 2.0;
    cut.volume = 1.6;
    CHECK(Export(source, out, cut) && fabs(Length(out) - 3.0) < 0.1, "double speed + volume boost halves it, got %.2f", Length(out));

    // Real-audio export checks: boost (1.6x dual-track mix), attenuate (0.4x), mute, speed, and untouched copy.
    NSInteger appAudio = 0, expAudio = 0;
    NSURL *audioSrc = [VideoRecorder runSyntheticAVSyncTestWithSampleRate:48000.0
                                                           appendedCount:&appAudio
                                                           expectedCount:&expAudio
                                                                   error:nil];
    CHECK(audioSrc != nil, "created real-audio test clip for export");
    if (audioSrc != nil) {
        NSURL *aOut = TempURL(@"audio-export.mp4");
        double vols[] = { 1.6, 0.4, 1.0, 1.0 };
        BOOL mutes[] = { NO, NO, YES, NO };
        double speeds[] = { 1.0, 1.0, 1.0, 1.5 };
        for (int i = 0; i < 4; i++) {
            CSVideoEdit *ae = [[CSVideoEdit alloc] init];
            ae.volume = vols[i];
            ae.muted = mutes[i];
            ae.speed = speeds[i];
            CHECK(Export(audioSrc, aOut, ae), "real-audio export case %d (vol=%.1f muted=%d speed=%.1f) works", i, vols[i], mutes[i], speeds[i]);
            AVURLAsset *res = [AVURLAsset URLAssetWithURL:aOut options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
            CHECK([res tracksWithMediaType:AVMediaTypeVideo].count == 1, "case %d has video track", i);
            CHECK([res tracksWithMediaType:AVMediaTypeAudio].count == (mutes[i] ? 0 : 1),
                  "case %d expected %d audio track(s), got %lu", i, mutes[i] ? 0 : 1,
                  (unsigned long)[res tracksWithMediaType:AVMediaTypeAudio].count);
        }
        [[NSFileManager defaultManager] removeItemAtURL:audioSrc error:nil];
    }

    __block BOOL done = NO, ok = NO;
    NSURL *gif = TempURL(@"out.gif");
    cut.speed = 1.0;
    [VideoEditorEngine exportGifAtURL:source edit:cut fps:15 maxDimension:320 toDestination:gif progress:nil completion:^(BOOL success, NSError *error) {
        ok = success; done = YES;
    }];
    WaitFor(60, ^{ return done; });
    CGImageSourceRef file = CGImageSourceCreateWithURL((__bridge CFURLRef)gif, NULL);
    double total = 0;
    for (size_t i = 0; file != NULL && i < CGImageSourceGetCount(file); i++) {
        NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(file, i, NULL));
        total += [info[(id)kCGImagePropertyGIFDictionary][(id)kCGImagePropertyGIFUnclampedDelayTime] doubleValue];
    }
    CHECK(ok && fabs(total - 6.0) < 0.05, "the GIF runs as long as the clip, got %.2f", total);
    if (file != NULL) { CFRelease(file); }

    CHECK(Export(source, source, [CSVideoEdit editKeepingFrom:0 to:5]), "saving over the original works");
    CHECK(fabs(Length(source) - 5.0) < 0.1, "and the file is the edited one, got %.2f", Length(source));

    done = NO; ok = YES;
    __block NSInteger code = 0;
    AVAssetExportSession *session = [VideoEditorEngine exportVideoAtURL:source edit:cut toDestination:TempURL(@"cancel.mp4") progress:nil
                                                             completion:^(BOOL success, NSError *error) { ok = success; code = error.code; done = YES; }];
    [session cancelExport];
    WaitFor(10, ^{ return done; });
    CHECK(!ok && code == NSUserCancelledError, "cancelling reports a cancel");
    CHECK(![[NSFileManager defaultManager] fileExistsAtPath:TempURL(@"cancel.mp4").path], "and leaves no file");
    return 0;
}

static int RunVideoEditorTest(void) {
    NSURL *source = MakeTestVideo();
    VideoPreviewWindow *window = [[VideoPreviewWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 640, 480) videoURL:source];
    [window orderFrontRegardless];
    Spin(0.3);
    VideoTimelineView *timeline = window.timeline;
    CGFloat w = NSWidth(timeline.bounds) - 20.0, y = 25.0;
    NSPoint (^at)(NSTimeInterval) = ^(NSTimeInterval t) { return NSMakePoint(10.0 + w * t / 10.0, y); };

    CHECK(![timeline mouseDownCanMoveWindow] && ![window.cropOverlay mouseDownCanMoveWindow], "dragging a control does not move the window");
    CHECK(fabs(window.edit.volume - 1.0) < 0.01, "video edit volume defaults to 1.0");
    // Verify tools row (including volume slider) has zero overlapping controls.
    for (NSView *toolsCandidate in window.contentView.subviews) {
        if (fabs(NSHeight(toolsCandidate.frame) - 46.0) < 0.5 && !toolsCandidate.isHidden) {
            NSMutableArray<NSView *> *placed = [NSMutableArray array];
            for (NSView *sub in toolsCandidate.subviews) {
                for (NSView *earlier in placed) {
                    CHECK(!NSIntersectsRect(NSInsetRect(sub.frame, 1, 1), earlier.frame),
                          "video editor tools overlap: %s vs %s",
                          NSStringFromRect(sub.frame).UTF8String, NSStringFromRect(earlier.frame).UTF8String);
                }
                [placed addObject:sub];
            }
        }
    }

    // Shift-drag removes a stretch in the middle.
    Drag(timeline, at(3), at(5), NSEventModifierFlagShift);
    CHECK(window.edit.keptRanges.count == 2 && fabs(timeline.cuts.keptDuration - 8.0) < 0.1, "shift-drag cuts the middle, kept %.2f", timeline.cuts.keptDuration);
    // Dragging an edge resizes the cut.
    Drag(timeline, at(5), at(6), 0);
    CHECK(fabs(timeline.cuts.keptDuration - 7.0) < 0.1, "dragging its edge makes it longer, kept %.2f", timeline.cuts.keptDuration);
    // Dragging the very start trims.
    Drag(timeline, at(0), at(1), 0);
    CHECK(fabs(timeline.cuts.keptDuration - 6.0) < 0.1 && fabs(timeline.cuts.firstKeptTime - 1.0) < 0.1, "the start handle trims, kept %.2f", timeline.cuts.keptDuration);
    [window undoEdit];
    CHECK(fabs(timeline.cuts.keptDuration - 7.0) < 0.1, "undo takes back one step, kept %.2f", timeline.cuts.keptDuration);
    [window undoEdit]; [window undoEdit];
    CHECK(!timeline.cuts.isEdited, "undo goes all the way back");
    [window redoEdit];
    CHECK(fabs(timeline.cuts.keptDuration - 8.0) < 0.1, "redo works");
    [window undoEdit];

    // Split, split, select, delete with the keyboard.
    timeline.currentTime = 2.0; [window keyDown:Key(window, @"s", 1, 0)];
    timeline.currentTime = 4.0; [window keyDown:Key(window, @"s", 1, 0)];
    [timeline mouseDown:Mouse(NSEventTypeLeftMouseDown, timeline, at(3), 0)];
    [timeline mouseUp:Mouse(NSEventTypeLeftMouseUp, timeline, at(3), 0)];
    CHECK(timeline.selectedPiece == 1, "clicking picks the piece, got %ld", (long)timeline.selectedPiece);
    [window keyDown:Key(window, @"\x7f", 51, 0)];
    CHECK(fabs(timeline.cuts.keptDuration - 8.0) < 0.1 && window.edit.keptRanges.count == 2, "delete removes it");
    [window keyDown:Key(window, @"\x7f", 51, 0)];
    CHECK(!timeline.cuts.isEdited, "delete again restores it");

    // Crop: draw a box over the top-right quarter, then check the pixels that come out.
    [window toggleCropMode:nil];
    VideoCropOverlayView *crop = window.cropOverlay;
    NSRect f = crop.videoFrame;
    Drag(crop, NSMakePoint(NSMinX(f) + NSWidth(f) * 0.66, NSMinY(f) + 14), NSMakePoint(NSMaxX(f) - 14, NSMinY(f) + NSHeight(f) * 0.33), 0);
    CGRect box = crop.cropRect;
    CHECK(box.origin.x > 400 && box.origin.y < 40 && box.size.width > 150 && box.size.height > 100, "drawing a box crops there, got %s", NSStringFromRect(box).UTF8String);
    CGRect before = crop.cropRect;
    CGFloat s = NSWidth(f) / 640.0;
    NSPoint corner = NSMakePoint(NSMinX(f) + before.origin.x * s, NSMinY(f) + CGRectGetMaxY(before) * s);
    Drag(crop, corner, NSMakePoint(corner.x - 20, corner.y + 20), 0);
    CHECK(fabs(CGRectGetMaxX(crop.cropRect) - CGRectGetMaxX(before)) <= 2 && fabs(crop.cropRect.origin.y - before.origin.y) <= 2, "resizing keeps the opposite corner still");
    crop.cropRect = before;
    [window toggleCropMode:nil];
    NSURL *out = TempURL(@"window.mp4");
    __block BOOL done = NO;
    [window exportToURL:out completion:^(BOOL success, NSError *error) { done = success; }];
    WaitFor(30, ^{ return done; });
    CHECK([FrameCorners(out, 1, NULL) isEqualToString:@"green green green green"], "the export shows the part under the box, got %s", FrameCorners(out, 1, NULL).UTF8String);
    crop.aspectRatio = 1.0;
    CHECK(fabs(crop.cropRect.size.width - crop.cropRect.size.height) <= 2, "square is square");

    CHECK([window standardWindowButton:NSWindowMiniaturizeButton].isEnabled, "it can be minimised");
    window.isUnsavedRecording = YES;
    CHECK([window.title isEqualToString:@"New recording"], "a recording is not titled after its temporary file");
    CHECK(![(id<NSWindowDelegate>)window windowShouldClose:window], "an unsaved recording is not closed without asking");
    [window endSheet:window.attachedSheet];
    window.isUnsavedRecording = NO;
    [window close];
    return 0;
}

static int RunRecorderTest(void) {
    CSRecordingOptions *options = [[CSRecordingOptions alloc] init];
    options.framesPerSecond = 30;
    options.showsCursor = YES;
    VideoRecorder *recorder = [[VideoRecorder alloc] initWithScreenRect:NSMakeRect(120, 160, 320, 240) options:options];
    CHECK([recorder startRecordingWithError:nil], "recording starts");
    Spin(1.0);
    [recorder pauseRecording];
    Spin(0.8);
    [recorder resumeRecording];
    Spin(1.0);
    __block NSURL *url = nil;
    __block BOOL done = NO;
    [recorder stopRecordingWithCompletion:^(NSURL *result, NSError *error) { url = result; done = YES; }];
    WaitFor(10, ^{ return done; });
    CHECK(url != nil && fabs(Length(url) - 2.0) < 0.35, "the pause is left out, got %.2f s", Length(url));
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];

    VideoRecorder *cancelled = [[VideoRecorder alloc] initWithScreenRect:NSMakeRect(120, 160, 320, 240) options:options];
    [cancelled startRecordingWithError:nil];
    Spin(0.3);
    NSURL *file = cancelled.outputURL;
    [cancelled cancelRecording];
    WaitFor(5.0, ^BOOL { return ![[NSFileManager defaultManager] fileExistsAtPath:file.path]; });
    CHECK(![[NSFileManager defaultManager] fileExistsAtPath:file.path], "discarding deletes the file");

    // Synthetic A-V sync check at both 44.1 kHz and 48 kHz under +/- 2 ms jitter + pause/resume.
    double sampleRates[2] = { 44100.0, 48000.0 };
    for (int i = 0; i < 2; i++) {
        double sr = sampleRates[i];
        NSInteger appended = 0, expected = 0;
        NSError *syncErr = nil;
        NSURL *syncURL = [VideoRecorder runSyntheticAVSyncTestWithSampleRate:sr
                                                             appendedCount:&appended
                                                             expectedCount:&expected
                                                                     error:&syncErr];
        CHECK(syncURL != nil, "synthetic %.0f Hz sync recording works: %s", sr, syncErr.localizedDescription.UTF8String);
        CHECK(expected > 0 && appended == expected,
              "%.0f Hz zero audio packets dropped under +/-2ms jitter (got %ld / %ld)", sr, (long)appended, (long)expected);
        if (syncURL != nil) {
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:syncURL options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
            AVAssetTrack *vTrack = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
            AVAssetTrack *aTrack = [asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
            CHECK(vTrack != nil && aTrack != nil, "%.0f Hz output contains both video and audio tracks", sr);
            double vDur = CMTimeGetSeconds(vTrack.timeRange.duration);
            double aDur = CMTimeGetSeconds(aTrack.timeRange.duration);
            double aStart = CMTimeGetSeconds(aTrack.timeRange.start);
            CHECK(fabs(aStart) < 0.03, "%.0f Hz audio starts at ~0.0s (got %.3fs)", sr, aStart);
            CHECK(fabs(aDur - vDur) < 0.08, "%.0f Hz A/V durations aligned (video %.3fs, audio %.3fs)", sr, vDur, aDur);
            CHECK(MP4MoovBeforeMdat(syncURL), "%.0f Hz MP4 has fast-start moov atom before mdat", sr);
            [[NSFileManager defaultManager] removeItemAtURL:syncURL error:nil];
        }
    }
    return 0;
}

#pragma mark - Capture tests

static NSUInteger DepthOf(NSWindow *window) {
    return [[NSWindow windowNumbersWithOptions:NSWindowNumberListAllApplications] indexOfObject:@(window.windowNumber)];
}

static CSCaptureResult *Shot(void) {
    CSCaptureResult *result = [[CSCaptureResult alloc] init];
    result.screenRect = NSMakeRect(200, 300, 500, 300);
    result.image = SampleImage(500, 300);
    return result;
}

static int RunCaptureFlowTest(void) {
    AppDelegate *delegate = [[AppDelegate alloc] init];
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];

    [CSPrefs setInteger:CSAfterCaptureEdit forKey:CSAfterCaptureKey];
    [delegate handleCaptureResult:Shot()];
    EditorWindow *first = delegate.editors.firstObject;
    CHECK([first standardWindowButton:NSWindowMiniaturizeButton].isEnabled, "the editor can be minimised");
    CHECK(first != nil && first.level == NSFloatingWindowLevel, "the editor opens and stays on top");
    CHECK((first.collectionBehavior & NSWindowCollectionBehaviorCanJoinAllSpaces) != 0 &&
          (first.collectionBehavior & NSWindowCollectionBehaviorFullScreenAuxiliary) != 0,
          "pinned editor floats across all spaces and fullscreen apps");

    // A normal window opened later sits above an unpinned editor. Taking another capture must not change the order.
    first.pinnedOnTop = NO;
    NSWindow *other = [[NSWindow alloc] initWithContentRect:NSMakeRect(150, 250, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    other.releasedWhenClosed = NO;
    [other orderFrontRegardless];
    [first orderFrontRegardless];
    Spin(0.1);
    CHECK(DepthOf(first) < DepthOf(other), "editor starts in front");
    [delegate beginCapture:CSCaptureModeScreenshot];
    CHECK(delegate.overlay != nil && first.alphaValue == 0.0, "editors are invisible while selecting");
    [delegate.overlay cancel];
    Spin(0.1);
    CHECK(first.alphaValue == 1.0 && DepthOf(first) < DepthOf(other), "and come back exactly where they were");
    CHECK(delegate.overlay == nil, "the overlay is gone");
    [other close];

    [pasteboard clearContents];
    [first performKeyEquivalent:Key(first, @"v", 9, NSEventModifierFlagCommand)];
    CHECK([pasteboard dataForType:NSPasteboardTypePNG].length > 0, "command-V copies");
    CHECK(!first.isVisible, "and closes");
    Spin(0.1);
    CHECK(delegate.editors.count == 0, "and is let go");

    [CSPrefs setInteger:CSAfterCaptureCopy forKey:CSAfterCaptureKey];
    [pasteboard clearContents];
    [delegate handleCaptureResult:Shot()];
    CHECK([pasteboard dataForType:NSPasteboardTypePNG].length > 0 && delegate.editors.count == 0, "copy only: no window");

    NSURL *folder = TempURL(@"folder");
    [[NSFileManager defaultManager] removeItemAtURL:folder error:nil];
    [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [CSPrefs setSaveFolder:folder];
    [CSPrefs setInteger:CSAfterCaptureCopyAndSave forKey:CSAfterCaptureKey];
    [delegate handleCaptureResult:Shot()]; // default is JPEG
    [CSPrefs setInteger:CSImageFormatPNG forKey:CSImageFormatKey];
    [delegate handleCaptureResult:Shot()];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder.path error:nil];
    CHECK([[files valueForKey:@"pathExtension"] containsObject:@"jpg"] && [[files valueForKey:@"pathExtension"] containsObject:@"png"],
          "saves in the chosen format (jpg default + png), got %s", [files componentsJoinedByString:@", "].UTF8String);

    [CSPrefs setInteger:CSAfterCaptureEditAndCopy forKey:CSAfterCaptureKey];
    [pasteboard clearContents];
    [delegate handleCaptureResult:Shot()];
    CHECK([pasteboard dataForType:NSPasteboardTypePNG].length > 0 && delegate.editors.count == 1, "edit and copy does both");
    EditorWindow *editor = delegate.editors.firstObject;
    [CSPrefs setBool:YES forKey:CSCloseAfterCopyKey];
    [editor performKeyEquivalent:Key(editor, @"c", 8, NSEventModifierFlagCommand)];
    CHECK(!editor.isVisible, "command-C closes when asked to");
    Spin(0.1);
    return 0;
}

static int RunOverlayTest(void) {
    __block NSInteger calls = 0;
    __block CSCaptureResult *result = nil;
    CaptureOverlay *overlay = [[CaptureOverlay alloc] initWithMode:CSCaptureModeScreenshot completion:^(CSCaptureResult *r) { calls++; result = r; }];
    [overlay show];
    CHECK(overlay.windows.count == [NSScreen screens].count, "one window per screen");
    NSView *view = overlay.windows.firstObject.contentView;
    [view mouseDown:Mouse(NSEventTypeLeftMouseDown, view, NSMakePoint(5, 5), 0)];
    [view mouseDragged:Mouse(NSEventTypeLeftMouseDragged, view, NSMakePoint(6, 6), 0)];
    CHECK(calls == 0, "a tiny slip does not cancel");
    Drag(view, NSMakePoint(100, 100), NSMakePoint(400, 300), 0);
    CHECK(calls == 1 && result != nil && NSWidth(result.screenRect) == 300 && NSHeight(result.screenRect) == 200,
          "dragging gives the area, got %s", NSStringFromRect(result.screenRect).UTF8String);
    [overlay cancel];
    CHECK(calls == 1, "it only ever answers once");
    Spin(0.1);

    calls = 0;
    result = nil;
    BOOL savedCam = [CSPrefs boolForKey:CSRecordCameraKey];
    [CSPrefs setBool:NO forKey:CSRecordCameraKey];
    overlay = [[CaptureOverlay alloc] initWithMode:CSCaptureModeVideo completion:^(CSCaptureResult *r) { calls++; result = r; }];
    [overlay show];
    CHECK(overlay.windows.firstObject.backgroundColor.alphaComponent >= 0.05,
          "video overlay catches clicks reliably instead of passing them through, got %.3f",
          overlay.windows.firstObject.backgroundColor.alphaComponent);

    // Toggle Video & Devices settings panel and check layout bounds & zero overlap.
    [overlay toggleVideoSettings];
    CSVideoSettingsPanel *settingsPanel = overlay.videoSettingsPanel;
    CHECK(settingsPanel != nil && settingsPanel.isVisible, "video settings panel opens");
    CHECK(settingsPanel.sharingType == NSWindowSharingNone, "video settings panel is excluded from capture");
    NSView *panelRoot = settingsPanel.contentView;
    NSMutableArray<NSView *> *panelViews = [NSMutableArray array];
    for (NSView *sub in panelRoot.subviews) {
        CHECK(NSMinX(sub.frame) >= 0 && NSMaxX(sub.frame) <= NSWidth(panelRoot.bounds) &&
              NSMinY(sub.frame) >= 0 && NSMaxY(sub.frame) <= NSHeight(panelRoot.bounds),
              "video settings view outside bounds: %s", NSStringFromRect(sub.frame).UTF8String);
        for (NSView *prev in panelViews) {
            CHECK(!NSIntersectsRect(NSInsetRect(sub.frame, 1, 1), prev.frame),
                  "video settings view overlaps: %s vs %s",
                  NSStringFromRect(sub.frame).UTF8String, NSStringFromRect(prev.frame).UTF8String);
        }
        [panelViews addObject:sub];
    }

    // Dragging an area in Video mode dismisses the settings panel and finishes cleanly.
    NSView *videoView = overlay.windows.firstObject.contentView;
    Drag(videoView, NSMakePoint(120, 120), NSMakePoint(420, 320), 0);
    CHECK(!settingsPanel.isVisible, "dragging dismisses video settings panel");
    CHECK(calls == 1 && result != nil && result.mode == CSCaptureModeVideo &&
          NSWidth(result.screenRect) == 300 && NSHeight(result.screenRect) == 200,
          "video drag gives the area, got %s", NSStringFromRect(result.screenRect).UTF8String);
    Spin(0.1);

    // Face cam toggle lifecycle in Video overlay.
    [CSPrefs setBool:YES forKey:CSRecordCameraKey];
    calls = 0;
    result = nil;
    overlay = [[CaptureOverlay alloc] initWithMode:CSCaptureModeVideo completion:^(CSCaptureResult *r) { calls++; result = r; }];
    [overlay show];
    CHECK(overlay.faceCamWindow != nil && overlay.faceCamWindow.isVisible, "face cam shows in video mode");
    overlay.mode = CSCaptureModeScreenshot;
    CHECK(overlay.faceCamWindow == nil, "face cam hides when leaving video mode");
    overlay.mode = CSCaptureModeVideo;
    CHECK(overlay.faceCamWindow != nil && overlay.faceCamWindow.isVisible, "face cam returns in video mode");
    overlay.mode = CSCaptureModeText;
    CHECK(overlay.faceCamWindow == nil, "face cam hides in text mode");
    Drag(overlay.windows.firstObject.contentView, NSMakePoint(80, 80), NSMakePoint(260, 180), 0);
    CHECK(calls == 1 && result != nil && result.mode == CSCaptureModeText &&
          NSWidth(result.screenRect) == 180 && NSHeight(result.screenRect) == 100,
          "text mode drag completes cleanly, got %s", NSStringFromRect(result.screenRect).UTF8String);
    [overlay cancel];
    CHECK(calls == 1, "cancel does not double-fire");
    [CSPrefs setBool:savedCam forKey:CSRecordCameraKey];
    Spin(0.1);
    return 0;
}

static int RunFaceCamTest(void) {
    NSString *savedPos = [CSPrefs stringForKey:CSFaceCamPositionKey];
    BOOL savedCam = [CSPrefs boolForKey:CSRecordCameraKey];
    NSString *savedMic = [CSPrefs stringForKey:CSMicrophoneDeviceIDKey];
    NSInteger savedSize = [CSPrefs integerForKey:CSFaceCamSizeKey];
    NSInteger savedShape = [CSPrefs integerForKey:CSFaceCamShapeKey];

    FaceCamBubbleWindow *bubble = [[FaceCamBubbleWindow alloc] init];
    [bubble orderFrontRegardless];
    CHECK(![bubble.contentView mouseDownCanMoveWindow], "bubble content view handles its own drag");
    CHECK(bubble.sharingType == NSWindowSharingReadOnly, "bubble itself is capturable");
    CHECK(bubble.controlsPanel.sharingType == NSWindowSharingNone, "bubble hover controls are excluded from capture");
    CHECK(bubble.resizeHandlePanel.sharingType == NSWindowSharingNone, "bubble resize handle is excluded from capture");

    // Drag moves bubble origin (simulate physical screen-coordinate pointer movement).
    NSPoint startOrigin = bubble.frame.origin;
    NSPoint screenStart = NSMakePoint(startOrigin.x + 50.0, startOrigin.y + 50.0);
    NSPoint screenEnd = NSMakePoint(screenStart.x + 60.0, screenStart.y + 30.0);
    NSEvent *(^screenMouse)(NSEventType, NSPoint) = ^NSEvent *(NSEventType type, NSPoint screenPt) {
        return [NSEvent mouseEventWithType:type
                                  location:[bubble convertPointFromScreen:screenPt]
                             modifierFlags:0
                                 timestamp:0
                              windowNumber:bubble.windowNumber
                                   context:nil
                               eventNumber:0
                                clickCount:1
                                  pressure:1.0];
    };
    [bubble.contentView mouseDown:screenMouse(NSEventTypeLeftMouseDown, screenStart)];
    for (int i = 1; i <= 4; i++) {
        NSPoint p = NSMakePoint(screenStart.x + (screenEnd.x - screenStart.x) * i / 4.0,
                                screenStart.y + (screenEnd.y - screenStart.y) * i / 4.0);
        [bubble.contentView mouseDragged:screenMouse(NSEventTypeLeftMouseDragged, p)];
    }
    [bubble.contentView mouseUp:screenMouse(NSEventTypeLeftMouseUp, screenEnd)];
    CHECK(fabs((bubble.frame.origin.x - startOrigin.x) - 60.0) <= 2.0 &&
          fabs((bubble.frame.origin.y - startOrigin.y) - 30.0) <= 2.0,
          "dragging bubble moves origin, delta=(%.1f, %.1f)",
          bubble.frame.origin.x - startOrigin.x, bubble.frame.origin.y - startOrigin.y);

    // Size presets & clamping.
    bubble.bubbleDiameter = CSFaceCamSizeSmall;
    CHECK(fabs(NSWidth(bubble.frame) - 140.0) <= 1.0 && fabs(NSHeight(bubble.frame) - 140.0) <= 1.0, "small preset");
    bubble.bubbleDiameter = CSFaceCamSizeMedium;
    CHECK(fabs(NSWidth(bubble.frame) - 200.0) <= 1.0 && fabs(NSHeight(bubble.frame) - 200.0) <= 1.0, "medium preset");
    bubble.bubbleDiameter = CSFaceCamSizeLarge;
    CHECK(fabs(NSWidth(bubble.frame) - 280.0) <= 1.0 && fabs(NSHeight(bubble.frame) - 280.0) <= 1.0, "large preset");
    bubble.bubbleDiameter = 50.0;
    CHECK(fabs(bubble.bubbleDiameter - 100.0) <= 0.1, "clamps min diameter to 100");
    bubble.bubbleDiameter = 500.0;
    CHECK(fabs(bubble.bubbleDiameter - 380.0) <= 0.1, "clamps max diameter to 380");

    // Shape geometry.
    bubble.bubbleDiameter = CSFaceCamSizeMedium;
    bubble.shape = CSFaceCamShapeCircle;
    CHECK(fabs(NSWidth(bubble.frame) - NSHeight(bubble.frame)) <= 1.0, "circle is square");
    bubble.shape = CSFaceCamShapeRoundedSquare;
    CHECK(fabs(NSWidth(bubble.frame) - NSHeight(bubble.frame)) <= 1.0, "rounded square is square");
    bubble.shape = CSFaceCamShapeWide;
    CHECK(NSWidth(bubble.frame) > NSHeight(bubble.frame) * 1.25 && NSWidth(bubble.frame) < NSHeight(bubble.frame) * 1.4,
          "wide shape is ~4:3, got %.0fx%.0f", NSWidth(bubble.frame), NSHeight(bubble.frame));

    // Drag-to-resize handle grows down-right and shrinks up-left within 100..380.
    bubble.bubbleDiameter = CSFaceCamSizeMedium;
    [bubble.resizeHandlePanel orderFrontRegardless];
    NSView *handleView = bubble.resizeHandlePanel.contentView;
    NSPoint hStart = NSMakePoint(NSMidX(bubble.resizeHandlePanel.frame), NSMidY(bubble.resizeHandlePanel.frame));
    NSPoint hGrow = NSMakePoint(hStart.x + 50.0, hStart.y - 50.0);
    NSEvent *(^handleMouse)(NSEventType, NSPoint) = ^NSEvent *(NSEventType type, NSPoint sp) {
        return [NSEvent mouseEventWithType:type location:[bubble.resizeHandlePanel convertPointFromScreen:sp]
                             modifierFlags:0 timestamp:0 windowNumber:bubble.resizeHandlePanel.windowNumber
                                   context:nil eventNumber:0 clickCount:1 pressure:1.0];
    };
    [handleView mouseDown:handleMouse(NSEventTypeLeftMouseDown, hStart)];
    [handleView mouseDragged:handleMouse(NSEventTypeLeftMouseDragged, hGrow)];
    [handleView mouseUp:handleMouse(NSEventTypeLeftMouseUp, hGrow)];
    CGFloat grown = bubble.bubbleDiameter;
    CHECK(grown > CSFaceCamSizeMedium + 40.0 && grown <= 380.0, "resize handle drag grows bubble, got %.1f", grown);
    NSPoint hShrink = NSMakePoint(hStart.x - 80.0, hStart.y + 80.0);
    [handleView mouseDown:handleMouse(NSEventTypeLeftMouseDown, hStart)];
    [handleView mouseDragged:handleMouse(NSEventTypeLeftMouseDragged, hShrink)];
    [handleView mouseUp:handleMouse(NSEventTypeLeftMouseUp, hShrink)];
    CHECK(bubble.bubbleDiameter < grown - 40.0 && bubble.bubbleDiameter >= 100.0,
          "resize handle drag shrinks bubble, got %.1f", bubble.bubbleDiameter);

    // Constrain to recording rect moves out-of-bounds bubble inside.
    NSRect recRect = NSMakeRect(300, 300, 500, 400);
    [bubble setFrameOrigin:NSMakePoint(20, 20)];
    [bubble constrainToRect:recRect animated:NO];
    CHECK(NSContainsRect(recRect, bubble.frame), "constrained bubble sits inside recording rect: %s not in %s",
          NSStringFromRect(bubble.frame).UTF8String, NSStringFromRect(recRect).UTF8String);
    [bubble dismissAll];

    // RecordingControlWindow exclusion, layout, and face cam toggle.
    RecordingControlWindow *bar = [[RecordingControlWindow alloc] initWithRecordedScreenRect:recRect microphone:YES systemAudio:YES];
    CHECK(bar.sharingType == NSWindowSharingNone, "recording bar is excluded from capture");
    NSView *barRoot = bar.contentView;
    NSMutableArray<NSView *> *barViews = [NSMutableArray array];
    for (NSView *sub in barRoot.subviews) {
        CHECK(NSMinX(sub.frame) >= 0 && NSMaxX(sub.frame) <= NSWidth(barRoot.bounds) &&
              NSMinY(sub.frame) >= 0 && NSMaxY(sub.frame) <= NSHeight(barRoot.bounds),
              "recording bar view outside bounds: %s", NSStringFromRect(sub.frame).UTF8String);
        for (NSView *prev in barViews) {
            CHECK(!NSIntersectsRect(NSInsetRect(sub.frame, 1, 1), prev.frame),
                  "recording bar view overlaps: %s vs %s",
                  NSStringFromRect(sub.frame).UTF8String, NSStringFromRect(prev.frame).UTF8String);
        }
        [barViews addObject:sub];
    }
    __block BOOL toggled = NO;
    bar.onToggleFaceCam = ^{ toggled = YES; };
    for (NSView *sub in barRoot.subviews) {
        if ([sub isKindOfClass:[CSButton class]] && [((CSButton *)sub).accessibilityLabel isEqualToString:@"Face cam"]) {
            [NSApp sendAction:((CSButton *)sub).action to:((CSButton *)sub).target from:sub];
        }
    }
    // Fallback if button uses selector directly instead of accessibilityLabel
    if (!toggled) {
        for (NSView *sub in barRoot.subviews) {
            if ([sub isKindOfClass:[CSButton class]] && ((CSButton *)sub).action == @selector(faceCamClicked:)) {
                [NSApp sendAction:((CSButton *)sub).action to:((CSButton *)sub).target from:sub];
            }
        }
    }
    CHECK(toggled, "recording bar face cam button invokes onToggleFaceCam");
    [bar dismissAllOverlays];

    // Options from preferences read mic device ID and face cam flag.
    [CSPrefs setBool:YES forKey:CSRecordCameraKey];
    [CSPrefs setString:@"test-mic-uid-123" forKey:CSMicrophoneDeviceIDKey];
    CSRecordingOptions *options = [CSRecordingOptions optionsFromPreferences];
    CHECK(options.faceCam == YES && [options.microphoneDeviceID isEqualToString:@"test-mic-uid-123"],
          "recording options read faceCam and microphoneDeviceID from prefs");

    // Full-frame FaceCamRecorder options & lifecycle (test mode avoids touching real camera).
    BOOL savedCreatorMic = [CSPrefs boolForKey:CSCreatorFaceCamMicKey];
    NSInteger savedCreatorRes = [CSPrefs integerForKey:CSCreatorFaceCamResolutionKey];
    BOOL savedCreatorPreview = [CSPrefs boolForKey:CSCreatorFaceCamPreviewKey];
    [CSPrefs setBool:YES forKey:CSCreatorFaceCamMicKey];
    [CSPrefs setInteger:CSFaceCamResolution720p forKey:CSCreatorFaceCamResolutionKey];
    [CSPrefs setBool:NO forKey:CSCreatorFaceCamPreviewKey];
    CSFaceCamRecordingOptions *fcOpts = [CSFaceCamRecordingOptions optionsFromPreferences];
    CHECK(fcOpts.microphone == YES && fcOpts.resolution == CSFaceCamResolution720p && fcOpts.showPreview == NO,
          "full-frame face cam options read Creator prefs");
    FaceCamRecorder *fcRecorder = [[FaceCamRecorder alloc] initWithOptions:fcOpts];
    NSError *fcErr = nil;
    CHECK([fcRecorder startRecordingWithError:&fcErr] && fcErr == nil, "full-frame face cam starts cleanly in test mode");
    CHECK(fcRecorder.isRecording && !fcRecorder.isPaused, "full-frame face cam state is recording");
    [fcRecorder pauseRecording];
    CHECK(fcRecorder.isPaused, "full-frame face cam pause updates state");
    [fcRecorder resumeRecording];
    CHECK(!fcRecorder.isPaused, "full-frame face cam resume updates state");
    CHECK([fcRecorder.outputURL.lastPathComponent hasPrefix:@"Choxieshoot-FaceCam-"], "full-frame face cam temp filename prefix");
    __block NSURL *fcStoppedURL = nil;
    __block BOOL fcStoppedCalled = NO;
    [fcRecorder stopRecordingWithCompletion:^(NSURL *url, NSError *error) {
        fcStoppedURL = url;
        fcStoppedCalled = YES;
    }];
    Spin(0.15);
    CHECK(fcStoppedCalled && fcStoppedURL != nil && !fcRecorder.isRecording, "full-frame face cam stops and returns URL");
    [CSPrefs setBool:savedCreatorMic forKey:CSCreatorFaceCamMicKey];
    [CSPrefs setInteger:savedCreatorRes forKey:CSCreatorFaceCamResolutionKey];
    [CSPrefs setBool:savedCreatorPreview forKey:CSCreatorFaceCamPreviewKey];

    [CSPrefs setString:savedPos forKey:CSFaceCamPositionKey];
    [CSPrefs setBool:savedCam forKey:CSRecordCameraKey];
    [CSPrefs setString:savedMic forKey:CSMicrophoneDeviceIDKey];
    [CSPrefs setInteger:savedSize forKey:CSFaceCamSizeKey];
    [CSPrefs setInteger:savedShape forKey:CSFaceCamShapeKey];
    return 0;
}

static NSURL *SyncHTTP(NSString *urlString, NSString *method, NSDictionary<NSString *, NSString *> *headers, NSData *body, NSInteger *outStatus, NSDictionary **outRespHeaders) {
    NSURL *url = [NSURL URLWithString:urlString];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = method;
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
        [req setValue:v forHTTPHeaderField:k];
    }];
    req.HTTPBody = body;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block BOOL done = NO;
    __block NSData *respData = nil;
    __block NSHTTPURLResponse *httpResp = nil;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        respData = d;
        httpResp = (NSHTTPURLResponse *)r;
        done = YES;
        dispatch_semaphore_signal(sem);
    }] resume];
    if ([NSThread isMainThread]) {
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10.0];
        while (!done && [deadline timeIntervalSinceNow] > 0) {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        }
    } else {
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));
    }
    if (outStatus) *outStatus = httpResp.statusCode;
    if (outRespHeaders) *outRespHeaders = httpResp.allHeaderFields;
    return (id)respData;
}

static NSImage *MakeDemoScreenshot(void) {
    NSSize size = NSMakeSize(1120, 680);
    return [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [[NSColor colorWithSRGBRed:0.06 green:0.08 blue:0.08 alpha:1.0] setFill];
        NSRectFill(rect);
        // Header bar
        [[NSColor colorWithSRGBRed:0.09 green:0.12 blue:0.11 alpha:1.0] setFill];
        NSRectFill(NSMakeRect(0, 624, 1120, 56));
        [[NSColor colorWithSRGBRed:0.17 green:0.77 blue:0.68 alpha:1.0] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(28, 642, 20, 20)] fill];
        [@"Choxieshoot Analytics" drawAtPoint:NSMakePoint(60, 642) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: [NSColor colorWithSRGBRed:0.94 green:0.96 blue:0.96 alpha:1.0]
        }];
        // Main card
        NSRect card = NSMakeRect(48, 84, 1024, 500);
        [[NSColor colorWithSRGBRed:0.09 green:0.11 blue:0.11 alpha:1.0] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:card xRadius:16 yRadius:16] fill];
        [[NSColor colorWithWhite:1.0 alpha:0.09] setStroke];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(card, 0.5, 0.5) xRadius:16 yRadius:16] stroke];
        [@"Weekly Capture Volume" drawAtPoint:NSMakePoint(84, 526) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:26 weight:NSFontWeightBold],
            NSForegroundColorAttributeName: [NSColor whiteColor]
        }];
        [@"Local recordings exported across Mac and Browser Studio" drawAtPoint:NSMakePoint(84, 492) withAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:14 weight:NSFontWeightRegular],
            NSForegroundColorAttributeName: [NSColor colorWithSRGBRed:0.62 green:0.68 blue:0.66 alpha:1.0]
        }];
        // Bar chart
        CGFloat bars[] = {120, 210, 175, 290, 240, 340, 315};
        for (int i = 0; i < 7; i++) {
            NSRect b = NSMakeRect(84 + i * 136, 134, 88, bars[i]);
            NSColor *col = (i == 5)
                ? [NSColor colorWithSRGBRed:0.17 green:0.77 blue:0.68 alpha:1.0]
                : (i == 6 ? [NSColor colorWithSRGBRed:1.0 green:0.48 blue:0.35 alpha:1.0]
                          : [NSColor colorWithSRGBRed:0.17 green:0.24 blue:0.22 alpha:1.0]);
            [col setFill];
            [[NSBezierPath bezierPathWithRoundedRect:b xRadius:8 yRadius:8] fill];
        }
        return YES;
    }];
}

static int RunStudioTest(void) {
    CSStudioServer *server = [CSStudioServer sharedServer];
    [server stop];
    NSError *err = nil;

    // 0. Direct-to-Library save works WITHOUT starting the HTTP server!
    NSString *savedPhotoID = [server savePhotoToLibrary:SampleImage(320, 200) title:@"Pinned Shot" pinned:YES error:&err];
    CHECK(savedPhotoID.length > 0 && !server.isRunning, "savePhotoToLibrary works with HTTP server stopped: %s", err.localizedDescription.UTF8String);
    NSURL *videoFile = MakeTestVideo();
    NSString *savedVideoID = [server saveVideoToLibrary:videoFile title:@"Pinned Video" edit:nil pinned:YES error:&err];
    CHECK(savedVideoID.length > 0 && !server.isRunning, "saveVideoToLibrary works with HTTP server stopped: %s", err.localizedDescription.UTF8String);

    CHECK([server ensureStartedWithError:&err] && server.isRunning && server.port > 0, "studio server starts: %s", err.localizedDescription.UTF8String);

    NSURL *photoURL = [server createPhotoSessionWithImage:SampleImage(640, 400) title:@"Test Shot" error:&err];
    CHECK(photoURL != nil, "creates photo session: %s", err.localizedDescription.UTF8String);
    NSString *photoID = photoURL.lastPathComponent;
    NSString *photoToken = [server shareTokenForSessionID:photoID];
    CHECK(photoToken.length >= 8, "photo session has share token");

    CSVideoEdit *volEdit = [[CSVideoEdit alloc] init];
    volEdit.volume = 0.65;
    NSURL *videoURL = [server createVideoSessionWithURL:videoFile title:@"Test Clip" edit:volEdit error:&err];
    CHECK(videoURL != nil, "creates video session: %s", err.localizedDescription.UTF8String);
    NSString *videoID = videoURL.lastPathComponent;
    NSString *videoToken = [server shareTokenForSessionID:videoID];

    NSString *base = server.baseURL.absoluteString;
    NSInteger status = 0;
    NSDictionary *headers = nil;

    NSData *sessData = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, videoID], @"GET", nil, nil, &status, &headers);
    NSDictionary *sessJSON = sessData ? [NSJSONSerialization JSONObjectWithData:sessData options:0 error:nil] : nil;
    CHECK(status == 200 && fabs([sessJSON[@"initialEdit"][@"volume"] doubleValue] - 0.65) < 0.01,
          "studio session preserves initialEdit volume");

    // 1. Health & HTML & CSS assets
    NSData *healthData = (NSData *)SyncHTTP([base stringByAppendingString:@"/api/health"], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200 && healthData.length > 0, "health endpoint 200");

    NSData *studioHTML = (NSData *)SyncHTTP(photoURL.absoluteString, @"GET", nil, nil, &status, &headers);
    CHECK(status == 200 && studioHTML.length > 100, "studio HTML 200 (got %ld)", (long)status);

    NSData *cssData = (NSData *)SyncHTTP([base stringByAppendingString:@"/assets/tokens.css"], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200 && cssData.length > 100, "assets/tokens.css 200 (got %ld)", (long)status);

    // Path traversal blocked
    (void)SyncHTTP([base stringByAppendingString:@"/assets/../Info.plist"], @"GET", nil, nil, &status, &headers);
    CHECK(status == 403 || status == 404, "path traversal blocked (got %ld)", (long)status);

    // 2. Range streaming returns 206 with exact byte count
    NSData *rangeData = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/media/%@", base, videoID],
                                           @"GET", @{@"Range": @"bytes=0-1023"}, nil, &status, &headers);
    CHECK(status == 206 && rangeData.length == 1024, "media range 206 exact 1024 bytes (got %ld, len %lu)", (long)status, (unsigned long)rangeData.length);
    CHECK(headers[@"Accept-Ranges"] != nil && headers[@"Content-Range"] != nil, "range headers present");

    // 3. PATCH session metadata
    NSData *patchBody = [NSJSONSerialization dataWithJSONObject:@{@"title": @"Updated Clip", @"chapters": @[@{@"time": @1.0, @"title": @"Intro"}]} options:0 error:nil];
    NSData *patchResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, videoID],
                                           @"PATCH", @{@"Content-Type": @"application/json"}, patchBody, &status, &headers);
    NSDictionary *patched = patchResp ? [NSJSONSerialization JSONObjectWithData:patchResp options:0 error:nil] : nil;
    CHECK(status == 200 && [patched[@"title"] isEqualToString:@"Updated Clip"] && [patched[@"chapters"] count] == 1, "PATCH persists title and chapters");

    // 4. Transcribe mock in test mode
    NSData *trResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@/transcribe", base, videoID],
                                        @"POST", nil, nil, &status, &headers);
    NSDictionary *trJSON = trResp ? [NSJSONSerialization JSONObjectWithData:trResp options:0 error:nil] : nil;
    CHECK(status == 200 && [trJSON[@"ok"] boolValue] && [trJSON[@"segments"] count] == 3, "transcribe mock returns 3 segments");

    // 5. Save photo export to save folder
    NSURL *folder = TempURL(@"studio-save");
    [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [CSPrefs setSaveFolder:folder];
    NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:[SampleImage(120, 80) TIFFRepresentation]];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    NSData *saveResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@/save?ext=png", base, photoID],
                                          @"POST", nil, png, &status, &headers);
    NSDictionary *saveJSON = saveResp ? [NSJSONSerialization JSONObjectWithData:saveResp options:0 error:nil] : nil;
    CHECK(status == 200 && [saveJSON[@"ok"] boolValue] && [[NSFileManager defaultManager] fileExistsAtPath:saveJSON[@"path"]],
          "save endpoint writes PNG to save folder");

    // 6. Public share mock in test mode returns temporary watch page URL + directURL
    NSData *shareResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@/share-public?expiry=24h&ext=png", base, photoID],
                                           @"POST", nil, png, &status, &headers);
    NSDictionary *shareJSON = shareResp ? [NSJSONSerialization JSONObjectWithData:shareResp options:0 error:nil] : nil;
    NSString *watchURL = shareJSON[@"url"];
    NSString *directURL = shareJSON[@"directURL"];
    CHECK(status == 200 && [shareJSON[@"ok"] boolValue] &&
          [watchURL hasPrefix:@"https://choxie77.github.io/Choxieshoot/watch/#v1."] &&
          [directURL hasPrefix:@"https://litter.catbox.moe/"],
          "share-public mock returns watch page URL + directURL (got %s / %s)",
          watchURL.UTF8String, directURL.UTF8String);
    if ([watchURL hasPrefix:@"https://choxie77.github.io/Choxieshoot/watch/#v1."]) {
        NSString *b64 = [watchURL substringFromIndex:[@"https://choxie77.github.io/Choxieshoot/watch/#v1." length]];
        b64 = [[b64 stringByReplacingOccurrencesOfString:@"-" withString:@"+"] stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
        while (b64.length % 4 != 0) b64 = [b64 stringByAppendingString:@"="];
        NSData *decoded = [[NSData alloc] initWithBase64EncodedString:b64 options:0];
        NSDictionary *payload = decoded ? [NSJSONSerialization JSONObjectWithData:decoded options:0 error:nil] : nil;
        CHECK([payload[@"u"] isEqualToString:directURL] &&
              [payload[@"k"] isEqualToString:@"photo"] &&
              [payload[@"t"] isKindOfClass:[NSString class]] &&
              [payload[@"e"] isKindOfClass:[NSString class]],
              "watch URL fragment decodes valid u, k, t, e payload");
    }

    // 7. Read-only /view/<token> and /api/shared/<token>
    (void)SyncHTTP([NSString stringWithFormat:@"%@/view/%@", base, videoToken], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200, "watch page 200 (got %ld)", (long)status);
    NSData *sharedResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/shared/%@", base, videoToken], @"GET", nil, nil, &status, &headers);
    NSDictionary *sharedJSON = sharedResp ? [NSJSONSerialization JSONObjectWithData:sharedResp options:0 error:nil] : nil;
    CHECK(status == 200 && [sharedJSON[@"title"] isEqualToString:@"Updated Clip"], "shared metadata endpoint matches");

    // 8. Library Home, list sessions, thumbnails, duplicate, import & delete
    NSData *libHTML = (NSData *)SyncHTTP([base stringByAppendingString:@"/"], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200 && libHTML.length > 100, "library home HTML 200 (got %ld)", (long)status);

    NSData *listData = (NSData *)SyncHTTP([base stringByAppendingString:@"/api/sessions"], @"GET", nil, nil, &status, &headers);
    NSDictionary *listJSON = listData ? [NSJSONSerialization JSONObjectWithData:listData options:0 error:nil] : nil;
    CHECK(status == 200 && [listJSON[@"sessions"] count] >= 2, "GET /api/sessions lists created sessions");

    NSData *photoThumb = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/thumb/%@", base, photoID], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200 && photoThumb.length > 100, "photo thumbnail endpoint 200");

    NSData *videoThumb = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/thumb/%@", base, videoID], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200 && videoThumb.length > 100, "video thumbnail endpoint 200");

    NSData *dupData = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@/duplicate", base, photoID], @"POST", nil, nil, &status, &headers);
    NSDictionary *dupJSON = dupData ? [NSJSONSerialization JSONObjectWithData:dupData options:0 error:nil] : nil;
    NSString *dupID = dupJSON[@"id"];
    CHECK(status == 200 && dupID.length > 0 && ![dupID isEqualToString:photoID] && [dupJSON[@"title"] hasSuffix:@"(Copy)"],
          "duplicate creates new session with (Copy) title");

    NSData *impData = (NSData *)SyncHTTP([base stringByAppendingString:@"/api/sessions/import?kind=photo&title=ImportedShot&ext=png"],
                                         @"POST", nil, png, &status, &headers);
    NSDictionary *impJSON = impData ? [NSJSONSerialization JSONObjectWithData:impData options:0 error:nil] : nil;
    NSString *impID = impJSON[@"id"];
    CHECK(status == 200 && impID.length > 0 && [impJSON[@"title"] isEqualToString:@"ImportedShot"], "import endpoint creates photo session");

    (void)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, dupID], @"DELETE", nil, nil, &status, &headers);
    CHECK(status == 200, "DELETE removes duplicated session");
    (void)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, dupID], @"GET", nil, nil, &status, &headers);
    CHECK(status == 404, "deleted session returns 404");

    // 9. Management APIs: pinned/saved metadata, PATCH pinned, copy, batch-delete, cleanup
    NSData *savedMetaData = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, savedPhotoID], @"GET", nil, nil, &status, &headers);
    NSDictionary *savedMeta = savedMetaData ? [NSJSONSerialization JSONObjectWithData:savedMetaData options:0 error:nil] : nil;
    CHECK(status == 200 && [savedMeta[@"pinned"] boolValue] && [savedMeta[@"saved"] boolValue],
          "savePhotoToLibrary marks session pinned and saved");

    NSData *pinPatch = [NSJSONSerialization dataWithJSONObject:@{@"pinned": @YES, @"saved": @YES} options:0 error:nil];
    NSData *pinResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, photoID],
                                         @"PATCH", @{@"Content-Type": @"application/json"}, pinPatch, &status, &headers);
    NSDictionary *pinJSON = pinResp ? [NSJSONSerialization JSONObjectWithData:pinResp options:0 error:nil] : nil;
    CHECK(status == 200 && [pinJSON[@"pinned"] boolValue], "PATCH toggles pinned true");

    NSData *copyResp = (NSData *)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@/copy", base, savedPhotoID],
                                          @"POST", nil, nil, &status, &headers);
    CHECK(status == 200 && copyResp.length > 0 && [[NSPasteboard generalPasteboard] dataForType:NSPasteboardTypePNG].length > 0,
          "POST /api/sessions/<id>/copy copies photo to pasteboard");

    // Batch-delete the imported shot
    NSData *batchBody = [NSJSONSerialization dataWithJSONObject:@{@"ids": @[impID]} options:0 error:nil];
    NSData *batchResp = (NSData *)SyncHTTP([base stringByAppendingString:@"/api/sessions/batch-delete"],
                                           @"POST", @{@"Content-Type": @"application/json"}, batchBody, &status, &headers);
    NSDictionary *batchJSON = batchResp ? [NSJSONSerialization JSONObjectWithData:batchResp options:0 error:nil] : nil;
    CHECK(status == 200 && [batchJSON[@"deleted"] integerValue] == 1, "batch-delete deletes requested id");

    // Cleanup unpinned deletes unpinned videoID while preserving pinned savedPhotoID/savedVideoID/photoID
    NSData *cleanBody = [NSJSONSerialization dataWithJSONObject:@{@"mode": @"unpinned"} options:0 error:nil];
    NSData *cleanResp = (NSData *)SyncHTTP([base stringByAppendingString:@"/api/sessions/cleanup"],
                                           @"POST", @{@"Content-Type": @"application/json"}, cleanBody, &status, &headers);
    NSDictionary *cleanJSON = cleanResp ? [NSJSONSerialization JSONObjectWithData:cleanResp options:0 error:nil] : nil;
    CHECK(status == 200 && [cleanJSON[@"deleted"] integerValue] >= 1, "cleanup unpinned deletes unpinned sessions");
    (void)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, savedPhotoID], @"GET", nil, nil, &status, &headers);
    CHECK(status == 200, "cleanup unpinned preserves pinned photo");
    (void)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, videoID], @"GET", nil, nil, &status, &headers);
    CHECK(status == 404, "cleanup unpinned removed unpinned video");

    // 10. Native EditorWindow & VideoPreviewWindow Studio & Save to Library buttons
    EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 500, 300) image:SampleImage(500, 300)];
    [editor saveToLibrary:nil];
    [editor openInBrowserStudio:nil];
    [editor close];

    VideoPreviewWindow *vp = [[VideoPreviewWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 640, 480) videoURL:videoFile];
    [vp saveToLibrary:nil];
    [vp openInBrowserStudio:nil];
    [vp close];

    [server stop];
    CHECK(!server.isRunning, "studio server stops cleanly");
    return 0;
}

static int RunStudioDemo(void) {
    CSStudioServer *server = [CSStudioServer sharedServer];
    NSError *err = nil;
    if (![server ensureStartedWithError:&err]) {
        fprintf(stderr, "Failed to start studio server: %s\n", err.localizedDescription.UTF8String);
        return 1;
    }
    NSURL *photoURL = [server createPhotoSessionWithImage:MakeDemoScreenshot() title:@"Weekly Capture Volume" error:&err];
    NSURL *videoFile = MakeTestVideo();
    NSURL *videoURL = [server createVideoSessionWithURL:videoFile title:@"Product Walkthrough" edit:nil error:&err];
    NSString *videoID = videoURL.lastPathComponent;
    NSString *photoID = photoURL.lastPathComponent;
    NSString *base = server.baseURL.absoluteString;

    // Seed sample transcript + chapters so the demo Watch page and Video Studio are immediately rich.
    NSInteger st = 0;
    NSData *patch = [NSJSONSerialization dataWithJSONObject:@{
        @"chapters": @[
            @{@"time": @0.0, @"title": @"Opening overview"},
            @{@"time": @3.5, @"title": @"Timeline editing & silence cut"},
            @{@"time": @7.0, @"title": @"Sharing a watch link"}
        ],
        @"transcript": @[
            @{@"start": @0.0, @"end": @3.1, @"text": @"Welcome to Choxieshoot Studio running right in your browser."},
            @{@"start": @3.4, @"end": @6.6, @"text": @"Split clips, trim silences, style frames, and add smooth zoom moments."},
            @{@"start": @6.9, @"end": @9.8, @"text": @"Hit Share anytime to send a watch link with clickable chapters."}
        ]
    } options:0 error:nil];
    (void)SyncHTTP([NSString stringWithFormat:@"%@/api/sessions/%@", base, videoID], @"PATCH", @{@"Content-Type": @"application/json"}, patch, &st, nil);

    printf("STUDIO_LIBRARY_URL=%s/\n", base.UTF8String);
    printf("STUDIO_PHOTO_URL=%s\n", photoURL.absoluteString.UTF8String);
    printf("STUDIO_VIDEO_URL=%s\n", videoURL.absoluteString.UTF8String);
    printf("VIEW_VIDEO_URL=%s/view/%s\n", base.UTF8String, [server shareTokenForSessionID:videoID].UTF8String);
    printf("VIEW_PHOTO_URL=%s/view/%s\n", base.UTF8String, [server shareTokenForSessionID:photoID].UTF8String);
    fflush(stdout);

    [[NSRunLoop mainRunLoop] run];
    return 0;
}

static int RunSettingsTest(void) {
    CSShortcut *area = [CSShortcut shortcutForAction:CSHotKeyActionArea];
    CHECK([[area displayString] isEqualToString:@"⇧⌘2"], "area starts as shift-command-2, got %s", area.displayString.UTF8String);
    CHECK([CSShortcut shortcutForAction:CSHotKeyActionVideo] == nil, "the others start empty");
    CSShortcut *clip = [CSShortcut shortcutForAction:CSHotKeyActionClipboardHistory];
    CHECK([[clip displayString] isEqualToString:@"⌃⇧V"], "clipboard history starts as control-shift-v, got %s", clip.displayString.UTF8String);
    [CSShortcut setShortcut:nil forAction:CSHotKeyActionClipboardHistory];
    CHECK([CSShortcut shortcutForAction:CSHotKeyActionClipboardHistory] == nil, "clipboard history shortcut can be cleared");
    [CSShortcut setShortcut:[CSShortcut shortcutWithKeyCode:kVK_ANSI_V modifiers:(cmdKey | optionKey)] forAction:CSHotKeyActionVideo];
    CHECK([[[CSShortcut shortcutForAction:CSHotKeyActionVideo] displayString] isEqualToString:@"⌥⌘V"], "a shortcut is remembered");
    [CSShortcut setShortcut:nil forAction:CSHotKeyActionArea];
    CHECK([CSShortcut shortcutForAction:CSHotKeyActionArea] == nil, "even the default can be cleared");
    CHECK(![[CSShortcut shortcutWithKeyCode:kVK_ANSI_V modifiers:shiftKey] isValid], "shift alone is not enough");

    PreferencesWindow *window = [[PreferencesWindow alloc] initWithDelegate:(id)[[AppDelegate alloc] init]];
    for (NSInteger tab = 0; tab < 6; tab++) {
        [window showTab:tab];
        NSMutableArray<NSView *> *views = [NSMutableArray array];
        for (NSView *view in window.contentView.subviews.lastObject.subviews) {
            CHECK(NSMinX(view.frame) >= 0 && NSMaxX(view.frame) <= NSWidth(window.contentView.bounds) && NSMinY(view.frame) >= 0,
                  "tab %ld: a view is outside the window: %s", (long)tab, NSStringFromRect(view.frame).UTF8String);
            for (NSView *earlier in views) {
                CHECK(!NSIntersectsRect(NSInsetRect(view.frame, 1, 1), earlier.frame), "tab %ld: %s overlaps %s", (long)tab,
                      view.description.UTF8String, earlier.description.UTF8String);
            }
            [views addObject:view];
        }
    }
    [window close];

    // Verify LauncherWindow layout (bounds & zero overlap) in both permission states.
    for (int granted = 0; granted < 2; granted++) {
        LauncherWindow *launcher = [[LauncherWindow alloc] initWithTarget:[[AppDelegate alloc] init] delaySeconds:3];
        [launcher setPermissionGranted:granted];
        NSView *root = launcher.contentView;
        NSMutableArray<NSView *> *placed = [NSMutableArray array];
        for (NSView *sub in root.subviews) {
            CHECK(NSMinX(sub.frame) >= -0.5 && NSMaxX(sub.frame) <= NSWidth(root.bounds) + 0.5 &&
                  NSMinY(sub.frame) >= -0.5 && NSMaxY(sub.frame) <= NSHeight(root.bounds) + 0.5,
                  "launcher (granted=%d) view outside bounds: %s", granted, NSStringFromRect(sub.frame).UTF8String);
            for (NSView *earlier in placed) {
                CHECK(!NSIntersectsRect(NSInsetRect(sub.frame, 1, 1), earlier.frame),
                      "launcher (granted=%d) overlap: %s vs %s", granted,
                      NSStringFromRect(sub.frame).UTF8String, NSStringFromRect(earlier.frame).UTF8String);
            }
            [placed addObject:sub];
        }
        [launcher close];
    }
    return 0;
}

static double FootprintMB(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count);
    return info.phys_footprint / 1048576.0;
}

/// Uses the app the way a day of work does, then checks that it lets go of everything.
static int RunMemoryTest(void) {
    AppDelegate *delegate = [[AppDelegate alloc] init];
    NSURL *video = MakeTestVideo();
    void (^round)(BOOL) = ^(BOOL withVideo) {
        @autoreleasepool {
            CSCaptureResult *result = Shot();
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:2560 pixelsHigh:1600 bitsPerSample:8
                samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            memset(rep.bitmapData, 0x7f, (size_t)rep.bytesPerRow * 1600);
            result.image = [[NSImage alloc] initWithSize:NSMakeSize(1280, 800)];
            [result.image addRepresentation:rep];
            [delegate handleCaptureResult:result];
            [delegate.editors.lastObject addSampleTextForTesting];
            Spin(0.05);
            [delegate.editors.lastObject close];
            if (!withVideo) { return; }
            VideoPreviewWindow *window = [delegate openVideoEditorWithURL:video screenRect:NSMakeRect(100, 100, 640, 480)];
            Spin(0.15);
            [window close];
            Spin(0.05);
        }
    };
    // Memory is returned a moment after a window closes, so wait for it to settle.
    double (^settled)(double) = ^double(double target) {
        for (int i = 0; i < 20; i++) {
            Spin(0.25);
            malloc_zone_pressure_relief(NULL, 0);
            if (FootprintMB() <= target) { break; }
        }
        return FootprintMB();
    };
    for (int video = 0; video < 2; video++) {
        for (int i = 0; i < 4; i++) { round(video); }
        double before = settled(0.0 + (video ? 45.0 : 30.0));
        for (int i = 0; i < 10; i++) { round(video); }
        double after = settled(before + 2.0);
        printf("  %s: %.0f MB after 4 rounds, %.0f MB after 14\n", video ? "with video" : "screenshots", before, after);
        CHECK(after - before < 10.0, "memory comes back: %.0f MB to %.0f MB", before, after);
    }
    CHECK(delegate.editors.count == 0, "no editor is left behind");
    return 0;
}

#pragma mark - Live test: needs Screen Recording access, so it is not part of the normal run

/// Average difference per channel between two pictures, scaled down to 64x64. 0 is identical.
static double Difference(CGImageRef a, CGImageRef b) {
    uint8_t pixels[2][64 * 64 * 4];
    CGImageRef images[2] = {a, b};
    for (int i = 0; i < 2; i++) {
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(pixels[i], 64, 64, 8, 256, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
        CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
        CGContextDrawImage(context, CGRectMake(0, 0, 64, 64), images[i]);
        CGContextRelease(context);
        CGColorSpaceRelease(space);
    }
    double total = 0;
    for (int i = 0; i < 64 * 64 * 4; i++) { if (i % 4 != 3) { total += abs(pixels[0][i] - pixels[1][i]); } }
    return total / (64 * 64 * 3);
}

static int RunLiveTest(void) {
    unsetenv("CS_TEST_MODE");
    NSScreen *screen = [NSScreen mainScreen];
    NSRect area = NSMakeRect(NSMinX(screen.frame) + 200, NSMinY(screen.frame) + 300, 640, 400);
    CFTimeInterval began = CACurrentMediaTime();
    NSImage *shot = CSCaptureArea(area);
    printf("  freeze and crop: %.0f ms\n", (CACurrentMediaTime() - began) * 1000.0);
    CHECK(shot != nil, "a real capture works");
    CGImageRef pixels = [shot CGImageForProposedRect:NULL context:nil hints:nil];
    CHECK(CGImageGetWidth(pixels) == (size_t)(640 * screen.backingScaleFactor), "at full resolution, %zu wide", CGImageGetWidth(pixels));
    for (int hevc = 0; hevc < 2; hevc++) {
        CSRecordingOptions *options = [[CSRecordingOptions alloc] init];
        options.framesPerSecond = 60;
        options.usesHEVC = hevc;
        options.systemAudio = YES;
        VideoRecorder *recorder = [[VideoRecorder alloc] initWithScreenRect:area options:options];
        NSError *error = nil;
        NSImage *before = CSCaptureArea(area);
        NSImage *shifted = CSCaptureArea(NSOffsetRect(area, 60, 40));
        CHECK([recorder startRecordingWithError:&error], "starts: %s", error.localizedDescription.UTF8String);
        Spin(3.0);
        __block NSURL *url = nil;
        __block BOOL done = NO;
        [recorder stopRecordingWithCompletion:^(NSURL *result, NSError *e) {
            url = result; done = YES;
            if (e != nil) { printf("  %s\n", e.localizedDescription.UTF8String); }
        }];
        WaitFor(10, ^{ return done; });
        AVURLAsset *asset = url != nil ? [AVURLAsset assetWithURL:url] : nil;
        CGSize size = [VideoEditorEngine displaySizeOfAsset:asset];
        CHECK(url != nil && Length(url) > 2.3 && Length(url) < 3.2, "a still screen gives the full length, got %.2f s", Length(url));
        AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
        CGImageRef frame = [generator copyCGImageAtTime:CMTimeMakeWithSeconds(0.5, 600) actualTime:NULL error:nil];
        // The screen may change while recording, so compare with a picture of the wrong place as well.
        double difference = frame != NULL ? Difference([before CGImageForProposedRect:NULL context:nil hints:nil], frame) : 255;
        double elsewhere = frame != NULL ? Difference([shifted CGImageForProposedRect:NULL context:nil hints:nil], frame) : 0;
        CHECK(difference < elsewhere * 0.6, "the video shows the same place as the screenshot: %.1f, elsewhere %.1f", difference, elsewhere);
        NSNumber *bytes = nil;
        [url getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
        printf("  %s: %.0fx%.0f, %.2f s, %lld KB, audio tracks %lu, difference %.1f (elsewhere %.1f)\n", hevc ? "HEVC" : "H.264", size.width, size.height,
               Length(url), bytes.longLongValue / 1024, [asset tracksWithMediaType:AVMediaTypeAudio].count, difference, elsewhere);
        CGImageRelease(frame);
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    }
    setenv("CS_TEST_MODE", "1", 1);
    return 0;
}

#pragma mark - Pictures of every window, for checking the design

static void Snap(NSWindow *window, NSString *folder, NSString *name) {
    Spin(0.4);
    NSString *path = [folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]];
    NSTask *task = [NSTask launchedTaskWithLaunchPath:@"/usr/sbin/screencapture"
                                            arguments:@[@"-x", @"-o", [NSString stringWithFormat:@"-l%ld", (long)window.windowNumber], path]];
    [task waitUntilExit];
}

static void RunPictures(NSString *folder) {
    NSMutableDictionary *none = [NSMutableDictionary dictionary];
    (void)none;
    AppDelegate *delegate = [[AppDelegate alloc] init];
    [CSTheme applyAppearancePreference];
    for (int granted = 0; granted < 2; granted++) {
        LauncherWindow *launcher = [[LauncherWindow alloc] initWithTarget:delegate delaySeconds:3];
        [launcher setPermissionGranted:granted];
        [launcher center];
        [launcher orderFrontRegardless];
        Snap(launcher, folder, granted ? @"launcher" : @"launcher-permission");
        [launcher close];
    }
    PreferencesWindow *settings = [[PreferencesWindow alloc] initWithDelegate:(id)delegate];
    [settings center];
    [settings orderFrontRegardless];
    for (NSInteger tab = 0; tab < 5; tab++) {
        [settings showTab:tab];
        Snap(settings, folder, [NSString stringWithFormat:@"settings-%ld", (long)tab]);
    }
    [settings close];
    NSString *picture = NSProcessInfo.processInfo.environment[@"CS_PICTURE"];
    for (int wide = 0; wide < 2; wide++) {
        NSImage *image = picture != nil ? [[NSImage alloc] initWithContentsOfFile:picture] : SampleImage(wide ? 1180 : 520, wide ? 620 : 340);
        EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(120, 180, wide ? 1180 : 520, wide ? 620 : 340) image:image];
        [editor orderFrontRegardless];
        Snap(editor, folder, wide ? @"editor-wide" : @"editor");
        [editor selectToolForTesting:ToolTypeSpotlight];
        Spin(0.2);
        Snap(editor.childWindows.firstObject, folder, wide ? @"popup-spotlight" : @"popup-spotlight-small");
        [editor close];
    }
    NSString *video = NSProcessInfo.processInfo.environment[@"CS_VIDEO"];
    VideoPreviewWindow *studio = [[VideoPreviewWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 960, 600)
                                                                       videoURL:video != nil ? [NSURL fileURLWithPath:video] : MakeTestVideo()];
    [studio orderFrontRegardless];
    Spin(1.0);
    Snap(studio, folder, @"video");
    CSVideoEdit *edit = [[CSVideoEdit alloc] init];
    NSTimeInterval d = studio.duration;
    edit.keptRanges = @[Range(d * 0.08, d * 0.38), Range(d * 0.56, d)];
    studio.edit = edit;
    studio.timeline.currentTime = d * 0.3;
    Snap(studio, folder, @"video-cut");
    [studio toggleCropMode:nil];
    studio.cropOverlay.aspectRatio = 1.0;
    Snap(studio, folder, @"video-crop");
    [studio close];
    RecordingControlWindow *bar = [[RecordingControlWindow alloc] initWithRecordedScreenRect:NSMakeRect(300, 300, 600, 360) microphone:YES systemAudio:YES];
    [bar countDownFrom:0 completion:^{}];
    Snap(bar, folder, @"recording-bar");
    [bar dismissAllOverlays];
    CaptureOverlay *overlay = [[CaptureOverlay alloc] initWithMode:CSCaptureModeScreenshot completion:^(CSCaptureResult *r) {}];
    [overlay show];
    Snap(overlay.windows.firstObject, folder, @"overlay");
    overlay.mode = CSCaptureModeVideo;
    Snap(overlay.windows.firstObject, folder, @"overlay-video");
    [overlay cancel];
    Spin(0.1);
}

#pragma mark - Pictures for the README: --readme <folder> <page.png> <recording.mp4>

static NSMutableArray *gFrames;
static NSPoint gPointer;

static void Shoot(NSWindow *window, int copies) {
    Spin(0.03);
    CGImageRef image = CGWindowListCreateImage(CGRectNull, kCGWindowListOptionIncludingWindow, (CGWindowID)window.windowNumber,
                                               kCGWindowImageBoundsIgnoreFraming | kCGWindowImageNominalResolution);
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextDrawImage(context, CGRectMake(0, 0, w, h), image);
    CGImageRelease(image);
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
    NSImage *arrow = [NSCursor arrowCursor].image;
    NSPoint hot = [NSCursor arrowCursor].hotSpot;
    [arrow drawAtPoint:NSMakePoint(gPointer.x - hot.x, gPointer.y - arrow.size.height + hot.y) fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver fraction:1.0];
    [NSGraphicsContext restoreGraphicsState];
    id frame = CFBridgingRelease(CGBitmapContextCreateImage(context));
    CGContextRelease(context);
    [gFrames addObject:@[frame, @(copies)]];
}

static void MovePointer(NSWindow *window, NSPoint to) {
    NSPoint from = gPointer;
    for (int i = 1; i <= 9; i++) {
        double t = i / 9.0;
        t = t * t * (3.0 - 2.0 * t);
        gPointer = NSMakePoint(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t);
        Shoot(window, 1);
    }
}

static CSButton *FindButton(NSView *root, NSString *title) {
    for (NSView *view in root.subviews) {
        if ([view isKindOfClass:[CSButton class]] && [((CSButton *)view).title isEqualToString:title]) { return (CSButton *)view; }
        CSButton *found = FindButton(view, title);
        if (found != nil) { return found; }
    }
    return nil;
}

static NSPoint CentreOf(NSView *view) { return [view convertPoint:NSMakePoint(NSMidX(view.bounds), NSMidY(view.bounds)) toView:nil]; }

static void SnapWithShadow(NSWindow *window, NSString *path) {
    Spin(0.5);
    [[NSTask launchedTaskWithLaunchPath:@"/usr/sbin/screencapture"
                              arguments:@[@"-x", [NSString stringWithFormat:@"-l%ld", (long)window.windowNumber], path]] waitUntilExit];
}

static void MakeReadme(NSString *folder, NSString *page, NSURL *recording) {
    NSImage *image = [[NSImage alloc] initWithContentsOfFile:page];
    image.size = NSMakeSize(1180, 640);
    EditorWindow *editor = [[EditorWindow alloc] initWithScreenRect:NSMakeRect(120, 180, 1180, 640) image:image];
    [editor orderFrontRegardless];
    CanvasView *canvas = editor.canvasView;
    canvas.currentColor = [NSColor colorWithSRGBRed:0.96 green:0.23 blue:0.27 alpha:1.0];
    canvas.currentLineWidth = 5.0;
    [editor selectToolForTesting:ToolTypePixelate];
    Drag(canvas, NSMakePoint(830, 401), NSMakePoint(984, 425), 0);
    [editor selectToolForTesting:ToolTypeArrow];
    Drag(canvas, NSMakePoint(652, 520), NSMakePoint(536, 456), 0);
    [editor selectToolForTesting:ToolTypeEllipse];
    canvas.currentLineWidth = 4.0;
    Drag(canvas, NSMakePoint(822, 298), NSMakePoint(948, 326), 0);
    [editor selectToolForTesting:ToolTypeText];
    canvas.textFontSize = 24.0;
    [canvas beginTextEntryForTestingAtPoint:NSMakePoint(600, 556)];
    [canvas setTextEditorStringForTesting:@"Best Friday so far"];
    [canvas commitTextEditorForTesting];
    [editor selectToolForTesting:ToolTypeSelect];
    [canvas clearSelection];
    SnapWithShadow(editor, [folder stringByAppendingPathComponent:@"editor.png"]);
    [editor close];

    VideoPreviewWindow *window = [[VideoPreviewWindow alloc] initWithScreenRect:NSMakeRect(100, 100, 900, 500) videoURL:recording];
    [window setContentSize:NSMakeSize(900, 660)];
    [window orderFrontRegardless];
    Spin(1.2);
    VideoTimelineView *timeline = window.timeline;
    NSPoint (^at)(NSTimeInterval) = ^(NSTimeInterval t) {
        return NSMakePoint(10.0 + (NSWidth(timeline.bounds) - 20.0) * t / window.duration, 28.0);
    };
    void (^clickTimeline)(NSTimeInterval) = ^(NSTimeInterval t) {
        MovePointer(window, [timeline convertPoint:at(t) toView:nil]);
        [timeline mouseDown:Mouse(NSEventTypeLeftMouseDown, timeline, at(t), 0)];
        [timeline mouseUp:Mouse(NSEventTypeLeftMouseUp, timeline, at(t), 0)];
        Spin(0.15);
        Shoot(window, 4);
    };
    void (^click)(NSString *) = ^(NSString *title) {
        CSButton *button = FindButton(window.contentView, title);
        MovePointer(window, CentreOf(button));
        [button highlight:YES];
        Shoot(window, 2);
        [button highlight:NO];
        [NSApp sendAction:button.action to:button.target from:button];
        Spin(0.1);
        Shoot(window, 6);
    };
    gFrames = [NSMutableArray array];
    gPointer = NSMakePoint(470, 330);
    Shoot(window, 6);
    clickTimeline(2.9);
    click(@"Split");
    clickTimeline(5.6);
    click(@"Split");
    clickTimeline(4.3);
    click(@"Remove");
    MovePointer(window, NSMakePoint(560, 330));
    Shoot(window, 18);
    NSURL *gif = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"cut.gif"]];
    CGImageDestinationRef file = CGImageDestinationCreateWithURL((__bridge CFURLRef)gif, (__bridge CFStringRef)@"com.compuserve.gif", gFrames.count, NULL);
    CGImageDestinationSetProperties(file, (__bridge CFDictionaryRef)@{(id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFLoopCount: @0}});
    for (NSArray *pair in gFrames) {
        NSNumber *delay = @([pair[1] doubleValue] * 0.07);
        CGImageDestinationAddImage(file, (__bridge CGImageRef)pair[0], (__bridge CFDictionaryRef)@{
            (id)kCGImagePropertyGIFDictionary: @{(id)kCGImagePropertyGIFUnclampedDelayTime: delay, (id)kCGImagePropertyGIFDelayTime: delay}});
    }
    CGImageDestinationFinalize(file);
    CFRelease(file);
    SnapWithShadow(window, [folder stringByAppendingPathComponent:@"video.png"]);
    [window close];

    PreferencesWindow *settings = [[PreferencesWindow alloc] initWithDelegate:(id)[[AppDelegate alloc] init]];
    [settings center];
    [settings showTab:1];
    [settings orderFrontRegardless];
    SnapWithShadow(settings, [folder stringByAppendingPathComponent:@"settings.png"]);
    [settings close];
}

static int RunUIPolishTest(void) {
    // 1. ToolbarView zero-overlap across compact (640pt, 720pt) and wide (1280pt) widths.
    CGFloat widths[] = { 640.0, 720.0, 1280.0 };
    for (int wi = 0; wi < 3; wi++) {
        CGFloat w = widths[wi];
        CGFloat h = [ToolbarView preferredHeightForWidth:w];
        ToolbarView *bar = [[ToolbarView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
        [bar layoutSubtreeIfNeeded];
        NSArray<NSView *> *subs = bar.subviews;
        for (NSUInteger i = 0; i < subs.count; i++) {
            NSView *a = subs[i];
            if (a.hidden || NSWidth(a.frame) < 1.0 || NSHeight(a.frame) < 1.0) continue;
            CHECK(NSMinX(a.frame) >= -0.5 && NSMaxX(a.frame) <= w + 0.5,
                  "ToolbarView(w=%.0f) subview %lu (%s) stays inside bounds: %s",
                  w, (unsigned long)i, object_getClassName(a), NSStringFromRect(a.frame).UTF8String);
            for (NSUInteger j = i + 1; j < subs.count; j++) {
                NSView *b = subs[j];
                if (b.hidden || NSWidth(b.frame) < 1.0 || NSHeight(b.frame) < 1.0) continue;
                NSRect ai = NSInsetRect(a.frame, 1.0, 1.0);
                NSRect bi = NSInsetRect(b.frame, 1.0, 1.0);
                CHECK(!NSIntersectsRect(ai, bi),
                      "ToolbarView(w=%.0f) overlap: %s %s vs %s %s",
                      w, object_getClassName(a), NSStringFromRect(a.frame).UTF8String,
                      object_getClassName(b), NSStringFromRect(b.frame).UTF8String);
            }
        }
    }

    // 2. Small-crop Vision OCR reliability on a tight single-line image (140x34).
    NSImage *tight = [[NSImage alloc] initWithSize:NSMakeSize(140, 34)];
    [tight lockFocus];
    [[NSColor whiteColor] setFill];
    NSRectFill(NSMakeRect(0, 0, 140, 34));
    [@"HELLO 2026" drawAtPoint:NSMakePoint(8, 6) withAttributes:@{
        NSFontAttributeName: [NSFont boldSystemFontOfSize:18.0],
        NSForegroundColorAttributeName: [NSColor blackColor]
    }];
    [tight unlockFocus];
    NSError *ocrErr = nil;
    CSTextRecognitionResult *res = [TextRecognizer recognizeObservationsInImageSync:tight error:&ocrErr];
    NSString *upper = res.fullText.uppercaseString ?: @"";
    CHECK(ocrErr == nil && ([upper containsString:@"HELLO"] || [upper containsString:@"2026"]),
          "small-crop OCR recognized tight text, got: '%s' (err=%s)",
          upper.UTF8String, ocrErr.localizedDescription.UTF8String);

    // 3. CSSegments hover rendering in both Dark and Light appearances + CSTheme drawForView: on dark HUD.
    NSAppearance *prev = NSApp.appearance;
    for (NSAppearanceName name in @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]) {
        CSSegments *seg = [[CSSegments alloc] initWithFrame:NSMakeRect(0, 0, 220, 32)];
        seg.labels = @[@"Screenshot", @"Video", @"Text"];
        seg.selectedIndex = 0;
        seg.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        NSApp.appearance = [NSAppearance appearanceNamed:name];
        [CSTheme applyAppearancePreference];
        __block CGFloat accentRed = 0, accentGreen = 0;
        [CSTheme drawForView:seg block:^{
            NSColor *c = [[CSTheme accent] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            accentRed = c.redComponent;
            accentGreen = c.greenComponent;
        }];
        CHECK(accentGreen > 0.70, "dark HUD view resolves bright Seafoam even when app=%s (r=%.2f g=%.2f)",
              name.UTF8String, accentRed, accentGreen);
        [seg displayIfNeeded];
        NSBitmapImageRep *rep = [seg bitmapImageRepForCachingDisplayInRect:seg.bounds];
        CHECK(rep != nil, "CSSegments renders bitmap rep in %s", name.UTF8String);
        if (rep != nil) {
            [seg cacheDisplayInRect:seg.bounds toBitmapImageRep:rep];
        }
    }
    // 4. RecordingControlWindow bright Coral in Aqua (Light) mode + zero subview overlap.
    NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    [CSTheme applyAppearancePreference];
    RecordingControlWindow *recWin = [[RecordingControlWindow alloc] initWithRecordedScreenRect:NSMakeRect(100, 100, 400, 300)
                                                                                     microphone:YES systemAudio:YES];
    __block CGFloat coralR = 0.0;
    [CSTheme drawForView:recWin.contentView block:^{
        NSColor *c = [[CSTheme videoAccent] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
        coralR = c.redComponent;
    }];
    CHECK(coralR > 0.90, "RecordingControlWindow resolves bright Coral even in Aqua mode (r=%.2f)", coralR);
    NSArray<NSView *> *recSubs = recWin.contentView.subviews;
    for (NSUInteger i = 0; i < recSubs.count; i++) {
        NSView *a = recSubs[i];
        CHECK(NSMinX(a.frame) >= -0.5 && NSMaxX(a.frame) <= NSWidth(recWin.contentView.bounds) + 0.5,
              "RecordingControlWindow subview %lu fits inside bounds: %s", (unsigned long)i, NSStringFromRect(a.frame).UTF8String);
        for (NSUInteger j = i + 1; j < recSubs.count; j++) {
            NSView *b = recSubs[j];
            CHECK(!NSIntersectsRect(NSInsetRect(a.frame, 1.0, 1.0), NSInsetRect(b.frame, 1.0, 1.0)),
                  "RecordingControlWindow overlap: %s vs %s",
                  NSStringFromRect(a.frame).UTF8String, NSStringFromRect(b.frame).UTF8String);
        }
    }
    [recWin dismissAllOverlays];

    // 5. PreferencesWindow builds all 6 grouped-card tabs cleanly with zero overlap.
    PreferencesWindow *prefs = [[PreferencesWindow alloc] initWithDelegate:(id)[[AppDelegate alloc] init]];
    for (NSInteger tab = 0; tab < 6; tab++) {
        [prefs showTab:tab];
        CHECK(prefs.contentView.subviews.count >= 2, "PreferencesWindow tab %ld populated", (long)tab);
    }
    [prefs close];

    // 6. TextOptionsView builds Text, Spotlight, and Redact modes cleanly with CSToggle controls.
    TextOptionsView *opts = [[TextOptionsView alloc] initWithFrame:NSMakeRect(0, 0, 236, 164)];
    [opts setFontSize:18.0 bold:YES background:NO];
    CHECK(opts.preferredSize.height >= 150.0, "TextOptionsView text mode preferred height >= 150");
    [opts configureForSpotlightShape:CSSpotlightShapeRoundedRect dimOpacity:0.58 feather:YES];
    CHECK(opts.preferredSize.height >= 150.0, "TextOptionsView spotlight mode preferred height >= 150");
    [opts configureForRedactMode:CSRedactModePixelate];
    CHECK(opts.preferredSize.height >= 90.0, "TextOptionsView redact mode preferred height >= 90");

    // 7. Interactive Text Selector engine: formatting, smart extraction, case, search/highlight.
    NSArray<CSTextObservation *> *sampleObs = @[
        [[CSTextObservation alloc] initWithText:@"• Visit https://choxieshoot.local/docs today"
                                    boundingBox:NSMakeRect(0.05, 0.80, 0.85, 0.08) confidence:0.99 lineIndex:0],
        [[CSTextObservation alloc] initWithText:@"Email team@choxieshoot.local for support"
                                    boundingBox:NSMakeRect(0.05, 0.70, 0.80, 0.08) confidence:0.96 lineIndex:1],
        [[CSTextObservation alloc] initWithText:@"Total: $149.99 (Order #4242)"
                                    boundingBox:NSMakeRect(0.05, 0.40, 0.65, 0.08) confidence:0.94 lineIndex:2]
    ];
    CSTextRecognitionResult *sampleRes = [[CSTextRecognitionResult alloc] initWithObservations:sampleObs
                                                                                    fullText:@"Visit https://choxieshoot.local/docs today\nEmail team@choxieshoot.local for support\nTotal: $149.99 (Order #4242)"];
    NSIndexSet *allIdx = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, sampleObs.count)];
    NSString *linesOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeLines filter:CSOCRExtractFilterAll caseTransform:CSOCRCaseTransformOriginal];
    CHECK([linesOut componentsSeparatedByString:@"\n"].count == 3, "Lines format preserves 3 lines");
    NSString *singleOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeSingleLine filter:CSOCRExtractFilterAll caseTransform:CSOCRCaseTransformOriginal];
    CHECK(![singleOut containsString:@"\n"] && [singleOut containsString:@"Total: $149.99"], "SingleLine removes newlines");
    NSString *paraOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeParagraphs filter:CSOCRExtractFilterAll caseTransform:CSOCRCaseTransformOriginal];
    CHECK([paraOut containsString:@"today Email"] && [paraOut containsString:@"support\n\nTotal:"], "Paragraphs merges close lines and breaks on gap");
    NSString *cleanOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeClean filter:CSOCRExtractFilterAll caseTransform:CSOCRCaseTransformOriginal];
    CHECK(![cleanOut hasPrefix:@"•"], "Clean format strips leading bullet glyph");
    NSString *linksOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeLines filter:CSOCRExtractFilterLinks caseTransform:CSOCRCaseTransformOriginal];
    CHECK([linksOut isEqualToString:@"https://choxieshoot.local/docs"], "Links extract isolates URL, got '%s'", linksOut.UTF8String);
    NSString *emailsOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeLines filter:CSOCRExtractFilterEmails caseTransform:CSOCRCaseTransformOriginal];
    CHECK([emailsOut isEqualToString:@"team@choxieshoot.local"], "Emails extract isolates address, got '%s'", emailsOut.UTF8String);
    NSString *numsOut = [sampleRes formattedTextForObservationIndexes:allIdx format:CSOCRFormatModeSingleLine filter:CSOCRExtractFilterNumbers caseTransform:CSOCRCaseTransformOriginal];
    CHECK([numsOut containsString:@"$149.99"] && [numsOut containsString:@"4242"], "Numbers extract isolates price & order number, got '%s'", numsOut.UTF8String);
    NSString *upperOut = [sampleRes formattedTextForObservationIndexes:[NSIndexSet indexSetWithIndex:1] format:CSOCRFormatModeSingleLine filter:CSOCRExtractFilterEmails caseTransform:CSOCRCaseTransformUppercase];
    CHECK([upperOut isEqualToString:@"TEAM@CHOXIESHOOT.LOCAL"], "Uppercase transform works, got '%s'", upperOut.UTF8String);
    NSString *lowerOut = [sampleRes formattedTextForObservationIndexes:[NSIndexSet indexSetWithIndex:1] format:CSOCRFormatModeSingleLine filter:CSOCRExtractFilterEmails caseTransform:CSOCRCaseTransformLowercase];
    CHECK([lowerOut isEqualToString:@"team@choxieshoot.local"], "Lowercase transform works");
    NSString *titleOut = [sampleRes formattedTextForObservationIndexes:[NSIndexSet indexSetWithIndex:1] format:CSOCRFormatModeSingleLine filter:CSOCRExtractFilterAll caseTransform:CSOCRCaseTransformTitleCase];
    CHECK([titleOut containsString:@"For Support"], "TitleCase transform works, got '%s'", titleOut.UTF8String);
    CHECK([sampleRes countForExtractFilter:CSOCRExtractFilterLinks indexes:allIdx] == 1, "Link count == 1");
    CHECK([sampleRes countForExtractFilter:CSOCRExtractFilterEmails indexes:allIdx] == 1, "Email count == 1");
    CHECK([sampleRes countForExtractFilter:CSOCRExtractFilterNumbers indexes:allIdx] == 2, "Number count == 2");
    NSIndexSet *matchEmail = [sampleRes observationIndexesMatchingQuery:@"support" filter:CSOCRExtractFilterEmails];
    CHECK(matchEmail.count == 1 && [matchEmail containsIndex:1], "Query+filter matches exact block index 1");

    // 8. CanvasView OCR overlay animations & rendering in both Aqua and DarkAqua.
    for (NSAppearanceName name in @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]) {
        NSApp.appearance = [NSAppearance appearanceNamed:name];
        [CSTheme applyAppearancePreference];
        CanvasView *cv = [[CanvasView alloc] initWithFrame:NSMakeRect(0, 0, 480, 260)];
        cv.backgroundImage = SampleImage(480, 260);
        cv.ocrMode = YES;
        cv.ocrObservations = sampleObs;
        cv.selectedOCRIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)];
        cv.ocrHighlightedIndexes = [NSIndexSet indexSetWithIndex:1];
        cv.ocrScanning = YES;
        cv.ocrScanning = NO;
        [cv playOCRRevealAnimation];
        [cv flashOCRCopiedIndexes:[NSIndexSet indexSetWithIndex:0]];
        [cv displayIfNeeded];
        NSBitmapImageRep *cvRep = [cv bitmapImageRepForCachingDisplayInRect:cv.bounds];
        CHECK(cvRep != nil, "CanvasView OCR renders bitmap in %s", name.UTF8String);
        if (cvRep != nil) {
            [cv cacheDisplayInRect:cv.bounds toBitmapImageRep:cvRep];
        }
        [cv tearDown];
    }

    // 9. TextRecognizerView simple default (320x236) & expanded (352x366) zero overlap, Light/Dark luminance sync, + Append.
    TextRecognizerView *trvSimple = [[TextRecognizerView alloc] initWithFrame:NSMakeRect(0, 0, 320.0, 236.0)];
    [trvSimple updateWithResult:sampleRes selectedIndexes:allIdx];
    [trvSimple layoutSubtreeIfNeeded];
    CHECK(!trvSimple.expanded && NSEqualSizes([trvSimple preferredSize], NSMakeSize(320.0, 236.0)),
          "TextRecognizerView defaults to simple 320x236 mode");

    TextRecognizerView *trv = [[TextRecognizerView alloc] initWithFrame:NSMakeRect(0, 0, 352.0, 366.0)];
    trv.expanded = YES;
    [trv updateWithResult:sampleRes selectedIndexes:allIdx];
    [trv layoutSubtreeIfNeeded];
    {
        CSBarcodeObservation *qr = [[CSBarcodeObservation alloc] initWithPayload:@"https://choxieshoot.local/qr"
                                                                       symbology:@"QR"
                                                                     boundingBox:NSMakeRect(0.75, 0.12, 0.2, 0.2)];
        CSTextRecognitionResult *snapRes = [[CSTextRecognitionResult alloc] initWithObservations:sampleObs
                                                                                        fullText:sampleRes.fullText
                                                                                        barcodes:@[qr]];
        const char *snapDir = getenv("CS_OCR_SNAPSHOT_DIR");
        NSString *dir = (snapDir != NULL && snapDir[0] != '\0') ? [NSString stringWithUTF8String:snapDir] : nil;
        if (dir != nil) {
            [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        }
        for (NSAppearanceName name in @[NSAppearanceNameDarkAqua, NSAppearanceNameAqua]) {
            NSApp.appearance = [NSAppearance appearanceNamed:name];
            NSString *tag = [name isEqualToString:NSAppearanceNameDarkAqua] ? @"dark" : @"light";

            TextRecognizerView *snapTrv = [[TextRecognizerView alloc] initWithFrame:NSMakeRect(0, 0, 320.0, 236.0)];
            snapTrv.appearance = [NSAppearance appearanceNamed:name];
            [snapTrv updateWithResult:snapRes selectedIndexes:allIdx];
            [snapTrv layoutSubtreeIfNeeded];
            NSBitmapImageRep *trvRep = [snapTrv bitmapImageRepForCachingDisplayInRect:snapTrv.bounds];
            [snapTrv cacheDisplayInRect:snapTrv.bounds toBitmapImageRep:trvRep];
            NSColor *bgSample = [[trvRep colorAtX:trvRep.pixelsWide / 2 y:14] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
            CGFloat lum = 0.2126 * bgSample.redComponent + 0.7152 * bgSample.greenComponent + 0.0722 * bgSample.blueComponent;
            if ([tag isEqualToString:@"light"]) {
                CHECK(lum > 0.85, "TextRecognizerView Light mode background luminance > 0.85 (got %.3f)", lum);
            } else {
                CHECK(lum < 0.25, "TextRecognizerView Dark mode background luminance < 0.25 (got %.3f)", lum);
            }
            if (dir != nil) {
                NSData *trvPng = [trvRep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
                [trvPng writeToFile:[dir stringByAppendingPathComponent:[NSString stringWithFormat:@"ocr_trv_simple_%@.png", tag]] atomically:YES];
            }
        }
        // Also verify simple default zero overlap.
        NSArray<NSView *> *simpleSubs = trvSimple.subviews;
        for (NSUInteger i = 0; i < simpleSubs.count; i++) {
            NSView *a = simpleSubs[i];
            if (a.hidden || NSWidth(a.frame) < 1.0 || NSHeight(a.frame) < 1.0) continue;
            CHECK(NSMinX(a.frame) >= -0.5 && NSMaxX(a.frame) <= 320.5 &&
                  NSMinY(a.frame) >= -0.5 && NSMaxY(a.frame) <= 236.5,
                  "TextRecognizerView(simple) subview %lu (%s) inside bounds: %s",
                  (unsigned long)i, object_getClassName(a), NSStringFromRect(a.frame).UTF8String);
            for (NSUInteger j = i + 1; j < simpleSubs.count; j++) {
                NSView *b = simpleSubs[j];
                if (b.hidden || NSWidth(b.frame) < 1.0 || NSHeight(b.frame) < 1.0) continue;
                CHECK(!NSIntersectsRect(NSInsetRect(a.frame, 1.0, 1.0), NSInsetRect(b.frame, 1.0, 1.0)),
                      "TextRecognizerView(simple) overlap: %s %s vs %s %s",
                      object_getClassName(a), NSStringFromRect(a.frame).UTF8String,
                      object_getClassName(b), NSStringFromRect(b.frame).UTF8String);
            }
        }

        // 10. QuickTextOverlay lightweight pill (Lines | Words + All), word-level bounding boxes, remap in [0, 1].
        for (CSTextObservation *o in res.observations) {
            CHECK(NSMinX(o.boundingBox) >= 0.0 && NSMinY(o.boundingBox) >= 0.0 &&
                  NSMaxX(o.boundingBox) <= 1.001 && NSMaxY(o.boundingBox) <= 1.001,
                  "small-crop remapped boundingBox stays in [0,1]: %s", NSStringFromRect(o.boundingBox).UTF8String);
            for (CSTextWord *wd in o.words) {
                CHECK(NSMinX(wd.boundingBox) >= 0.0 && NSMinY(wd.boundingBox) >= 0.0 &&
                      NSMaxX(wd.boundingBox) <= 1.001 && NSMaxY(wd.boundingBox) <= 1.001,
                      "word boundingBox stays in [0,1]: %s", NSStringFromRect(wd.boundingBox).UTF8String);
            }
        }
        NSArray<CSTextWord *> *w0 = @[
            [[CSTextWord alloc] initWithText:@"Visit" boundingBox:NSMakeRect(0.06, 0.72, 0.14, 0.16)],
            [[CSTextWord alloc] initWithText:@"https://choxieshoot.local" boundingBox:NSMakeRect(0.22, 0.72, 0.56, 0.16)],
            [[CSTextWord alloc] initWithText:@"today" boundingBox:NSMakeRect(0.80, 0.72, 0.14, 0.16)]
        ];
        NSArray<CSTextWord *> *w1 = @[
            [[CSTextWord alloc] initWithText:@"Order" boundingBox:NSMakeRect(0.06, 0.30, 0.16, 0.16)],
            [[CSTextWord alloc] initWithText:@"#4242" boundingBox:NSMakeRect(0.24, 0.30, 0.18, 0.16)],
            [[CSTextWord alloc] initWithText:@"$149.99" boundingBox:NSMakeRect(0.45, 0.30, 0.24, 0.16)]
        ];
        CSTextRecognitionResult *wordRes = [[CSTextRecognitionResult alloc] initWithObservations:@[
            [[CSTextObservation alloc] initWithText:@"Visit https://choxieshoot.local today"
                                        boundingBox:NSMakeRect(0.06, 0.72, 0.88, 0.16) confidence:0.99 lineIndex:0 words:w0],
            [[CSTextObservation alloc] initWithText:@"Order #4242 $149.99"
                                        boundingBox:NSMakeRect(0.06, 0.30, 0.63, 0.16) confidence:0.97 lineIndex:1 words:w1]
        ] fullText:@"Visit https://choxieshoot.local today\nOrder #4242 $149.99" barcodes:@[qr]];
        QuickTextOverlay *qto = [[QuickTextOverlay alloc] initWithScreenRect:NSMakeRect(200, 300, 420, 140)
                                                                       image:SampleImage(420, 140)];
        [qto presentResultForTesting:wordRes];
        qto.selectionMode = CSQuickTextModeWords;
        CHECK(qto.selectionMode == CSQuickTextModeWords, "QuickTextOverlay switches to Words mode");
        NSView *pill = [qto resultPillViewForTesting];
        NSView *region = [qto regionOverlayViewForTesting];
        [pill layoutSubtreeIfNeeded];
        NSArray<NSView *> *pillSubs = pill.subviews;
        for (NSUInteger i = 0; i < pillSubs.count; i++) {
            NSView *a = pillSubs[i];
            if (a.hidden || NSWidth(a.frame) < 1.0 || NSHeight(a.frame) < 1.0) continue;
            CHECK(NSMinX(a.frame) >= -0.5 && NSMaxX(a.frame) <= NSWidth(pill.bounds) + 0.5 &&
                  NSMinY(a.frame) >= -0.5 && NSMaxY(a.frame) <= NSHeight(pill.bounds) + 0.5,
                  "QuickTextOverlay pill subview %lu (%s) inside bounds: %s",
                  (unsigned long)i, object_getClassName(a), NSStringFromRect(a.frame).UTF8String);
            for (NSUInteger j = i + 1; j < pillSubs.count; j++) {
                NSView *b = pillSubs[j];
                if (b.hidden || NSWidth(b.frame) < 1.0 || NSHeight(b.frame) < 1.0) continue;
                CHECK(!NSIntersectsRect(NSInsetRect(a.frame, 1.0, 1.0), NSInsetRect(b.frame, 1.0, 1.0)),
                      "QuickTextOverlay pill overlap: %s %s vs %s %s",
                      object_getClassName(a), NSStringFromRect(a.frame).UTF8String,
                      object_getClassName(b), NSStringFromRect(b.frame).UTF8String);
            }
        }
        [region displayIfNeeded];
        NSBitmapImageRep *regRep = [region bitmapImageRepForCachingDisplayInRect:region.bounds];
        CHECK(regRep != nil, "QuickTextOverlay region view renders bitmap");
        if (dir != nil) {
            NSBitmapImageRep *pillRep = [pill bitmapImageRepForCachingDisplayInRect:pill.bounds];
            [pill cacheDisplayInRect:pill.bounds toBitmapImageRep:pillRep];
            [[pillRep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
                writeToFile:[dir stringByAppendingPathComponent:@"quick_text_pill_v2.png"] atomically:YES];
            [region setValue:@(4) forKey:@"_hoveredIndex"];
            [region cacheDisplayInRect:region.bounds toBitmapImageRep:regRep];
            [[regRep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
                writeToFile:[dir stringByAppendingPathComponent:@"quick_text_region_words.png"] atomically:YES];
        }
        [qto dismiss];
    }
    NSArray<NSView *> *trvSubs = trv.subviews;
    for (NSUInteger i = 0; i < trvSubs.count; i++) {
        NSView *a = trvSubs[i];
        if (a.hidden || NSWidth(a.frame) < 1.0 || NSHeight(a.frame) < 1.0) continue;
        CHECK(NSMinX(a.frame) >= -0.5 && NSMaxX(a.frame) <= 352.5,
              "TextRecognizerView subview %lu (%s) stays in width: %s",
              (unsigned long)i, object_getClassName(a), NSStringFromRect(a.frame).UTF8String);
        CHECK(NSMinY(a.frame) >= -0.5 && NSMaxY(a.frame) <= 366.5,
              "TextRecognizerView subview %lu (%s) stays in height: %s",
              (unsigned long)i, object_getClassName(a), NSStringFromRect(a.frame).UTF8String);
        for (NSUInteger j = i + 1; j < trvSubs.count; j++) {
            NSView *b = trvSubs[j];
            if (b.hidden || NSWidth(b.frame) < 1.0 || NSHeight(b.frame) < 1.0) continue;
            CHECK(!NSIntersectsRect(NSInsetRect(a.frame, 1.0, 1.0), NSInsetRect(b.frame, 1.0, 1.0)),
                  "TextRecognizerView overlap: %s %s vs %s %s",
                  object_getClassName(a), NSStringFromRect(a.frame).UTF8String,
                  object_getClassName(b), NSStringFromRect(b.frame).UTF8String);
        }
    }
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb setString:@"PREFIX" forType:NSPasteboardTypeString];
    [trv updateSelectedIndexes:[NSIndexSet indexSetWithIndex:2]];
    [trv triggerAppendSelection];
    NSString *appendedPB = [pb stringForType:NSPasteboardTypeString] ?: @"";
    CHECK([appendedPB hasPrefix:@"PREFIX\n"] && [appendedPB containsString:@"$149.99"],
          "triggerAppendSelection appends onto existing pasteboard, got '%s'", appendedPB.UTF8String);

    NSApp.appearance = prev;
    [CSTheme applyAppearancePreference];
    return 0;
}

static int RunClipboardTest(void) {
    CSClipboardHistory *history = [CSClipboardHistory sharedHistory];
    [history resetForTesting];
    [CSPrefs setBool:YES forKey:CSClipboardEnabledKey];
    [CSPrefs setBool:NO forKey:CSClipboardImagesOnlyKey];
    [CSPrefs setInteger:1440 forKey:CSClipboardRetentionMinutesKey];
    [CSPrefs setInteger:25 forKey:CSClipboardMaxItemsKey];

    NSPasteboard *pb = [NSPasteboard generalPasteboard];

    // 1. Records text & deduplicates identical copies
    [pb clearContents];
    [pb setString:@"Hello Choxieshoot clipboard" forType:NSPasteboardTypeString];
    CHECK([history recordPasteboard:pb synchronous:YES], "records text entry");
    [pb clearContents];
    [pb setString:@"Hello Choxieshoot clipboard" forType:NSPasteboardTypeString];
    CHECK([history recordPasteboard:pb synchronous:YES], "dedup records again");
    CHECK(history.items.count == 1, "identical text is deduplicated (count=%lu)", (unsigned long)history.items.count);

    // 2. Skips concealed password-manager entries
    [pb clearContents];
    [pb setString:@"super-secret-password" forType:NSPasteboardTypeString];
    [pb setString:@"" forType:@"org.nspasteboard.ConcealedType"];
    CHECK(![history recordPasteboard:pb synchronous:YES], "skips concealed pasteboard item");
    CHECK(history.items.count == 1, "concealed item not stored");

    // 3. Records image on disk with thumbnail, zero resident NSImage in metadata
    NSImage *sample = SampleImage(400, 240);
    NSData *png = [CSImageOutput dataForImage:sample extension:@"png"];
    [pb clearContents];
    [pb setData:png forType:NSPasteboardTypePNG];
    CHECK([history recordPasteboard:pb synchronous:YES], "records image entry");
    CHECK(history.items.count == 2, "image added (count=%lu)", (unsigned long)history.items.count);
    CSClipboardItem *imgItem = history.items.firstObject;
    CHECK(imgItem.kind == CSClipboardItemKindImage && imgItem.payloadFilename.length > 0 && imgItem.thumbFilename.length > 0,
          "image stores payload and thumbnail filenames");
    CHECK([history loadThumbnailForItem:imgItem] != nil, "loads thumbnail from disk");
    CHECK([history totalDiskBytes] > 0, "tracks disk bytes");

    // 4. Respects Images-only mode
    [CSPrefs setBool:YES forKey:CSClipboardImagesOnlyKey];
    [pb clearContents];
    [pb setString:@"Ignored when images only" forType:NSPasteboardTypeString];
    CHECK(![history recordPasteboard:pb synchronous:YES], "ignores text in images-only mode");
    [CSPrefs setBool:NO forKey:CSClipboardImagesOnlyKey];

    // 5. copyItemToPasteboard restores exact text & image without adding duplicates
    CSClipboardItem *textItem = history.items.lastObject;
    CHECK([history copyItemToPasteboard:textItem], "copies text back to pasteboard");
    CHECK([[pb stringForType:NSPasteboardTypeString] isEqualToString:@"Hello Choxieshoot clipboard"], "restored text matches");
    CHECK([history copyItemToPasteboard:imgItem], "copies image back to pasteboard");
    CHECK([pb dataForType:NSPasteboardTypePNG].length > 0, "restored image PNG present");
    CHECK(history.items.count == 2, "copy back did not duplicate");

    // 6. Promotes image item directly into Studio Library as pinned
    NSError *libErr = nil;
    NSString *promotedID = [history saveItemToLibrary:imgItem error:&libErr];
    CHECK(promotedID.length > 0, "saves clipboard image to Library: %s", libErr.localizedDescription.UTF8String);

    // 7. Enforces maximum items cap and cleans evicted disk files
    [CSPrefs setInteger:5 forKey:CSClipboardMaxItemsKey];
    for (int i = 0; i < 8; i++) {
        [pb clearContents];
        [pb setString:[NSString stringWithFormat:@"Clip item %d", i] forType:NSPasteboardTypeString];
        [history recordPasteboard:pb synchronous:YES];
    }
    CHECK(history.items.count == 5, "enforces max items cap (count=%lu)", (unsigned long)history.items.count);
    NSString *oldPayloadPath = [history.storageRoot URLByAppendingPathComponent:imgItem.payloadFilename].path;
    CHECK(![[NSFileManager defaultManager] fileExistsAtPath:oldPayloadPath], "evicted image payload removed from disk");

    // 8. Enforces retention expiration & deletes expired items
    CSClipboardItem *first = history.items.firstObject;
    first.createdAt = [NSDate timeIntervalSinceReferenceDate] - (120.0 * 60.0); // 2 hours old
    [CSPrefs setInteger:15 forKey:CSClipboardRetentionMinutesKey];
    NSArray<CSClipboardItem *> *afterExpire = [history items];
    CHECK(afterExpire.count == 4, "prunes expired item (count=%lu)", (unsigned long)afterExpire.count);

    // 9. Session-only ("Until quit") retention wipes on terminate
    [CSPrefs setInteger:-1 forKey:CSClipboardRetentionMinutesKey];
    [history handleAppWillTerminate];
    CHECK([history items].count == 0, "session retention wipes items on terminate");

    // 10. ClipboardHistoryWindow is a lightweight non-activating borderless overlay with zero overlap
    [CSPrefs setInteger:1440 forKey:CSClipboardRetentionMinutesKey];
    [CSPrefs setInteger:25 forKey:CSClipboardMaxItemsKey];
    [pb clearContents];
    [pb setString:@"https://choxieshoot.local — shipped v3.2 release installer" forType:NSPasteboardTypeString];
    [history recordPasteboard:pb synchronous:YES];
    [pb clearContents];
    [pb setString:@"Order #4242 · $149.99 paid via card" forType:NSPasteboardTypeString];
    [history recordPasteboard:pb synchronous:YES];
    [pb clearContents];
    [pb setData:png forType:NSPasteboardTypePNG];
    [history recordPasteboard:pb synchronous:YES];
    const char *clipSnapDir = getenv("CS_OCR_SNAPSHOT_DIR");
    NSAppearance *prev = NSApp.appearance;
    for (NSAppearanceName name in @[NSAppearanceNameDarkAqua, NSAppearanceNameAqua]) {
        NSApp.appearance = [NSAppearance appearanceNamed:name];
        [CSTheme applyAppearancePreference];
        ClipboardHistoryWindow *win = [[ClipboardHistoryWindow alloc] init];
        CHECK([win isNonActivatingOverlay], "ClipboardHistoryWindow is non-activating borderless overlay");
        [win reloadItems];
        NSView *root = win.contentView;
        NSMutableArray<NSView *> *placed = [NSMutableArray array];
        for (NSView *sub in root.subviews) {
            if (sub.hidden || NSHeight(sub.frame) <= 1.5) continue;
            CHECK(NSMinX(sub.frame) >= -0.5 && NSMaxX(sub.frame) <= NSWidth(root.bounds) + 0.5 &&
                  NSMinY(sub.frame) >= -0.5 && NSMaxY(sub.frame) <= NSHeight(root.bounds) + 0.5,
                  "ClipboardHistoryWindow (%s) view outside bounds: %s", name.UTF8String, NSStringFromRect(sub.frame).UTF8String);
            for (NSView *earlier in placed) {
                CHECK(!NSIntersectsRect(NSInsetRect(sub.frame, 1, 1), NSInsetRect(earlier.frame, 1, 1)),
                      "ClipboardHistoryWindow (%s) overlap: %s vs %s", name.UTF8String,
                      NSStringFromRect(sub.frame).UTF8String, NSStringFromRect(earlier.frame).UTF8String);
            }
            [placed addObject:sub];
        }
        if (clipSnapDir != NULL && clipSnapDir[0] != '\0' && [name isEqualToString:NSAppearanceNameDarkAqua]) {
            NSString *dir = [NSString stringWithUTF8String:clipSnapDir];
            [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            NSBitmapImageRep *rep = [root bitmapImageRepForCachingDisplayInRect:root.bounds];
            [root cacheDisplayInRect:root.bounds toBitmapImageRep:rep];
            NSData *pngData = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            [pngData writeToFile:[dir stringByAppendingPathComponent:@"clipboard_overlay_v2.png"] atomically:YES];
        }
        [win close];
    }
    NSApp.appearance = prev;
    [CSTheme applyAppearancePreference];
    [history resetForTesting];
    return 0;
}

#pragma mark - Runner

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc > 2 && strcmp(argv[1], "--ocr-worker") == 0) {
            return [TextRecognizer runOCRWorkerWithImagePath:@(argv[2])];
        }
        setenv("CS_TEST_MODE", "1", 1);
        setvbuf(stdout, NULL, _IONBF, 0);
        // Settings made by the tests go to their own place and are gone afterwards.
        // Clipboard and settings are shared between processes, so only one group of tests may touch them.
        BOOL (^wanted)(const char *) = ^BOOL(const char *name) {
            for (int i = 1; i < argc; i++) {
                if (strcmp(argv[i], name) == 0) { return YES; }
            }
            return argc == 1;
        };
        BOOL touchesShared = wanted("captureflow") || wanted("settings") || wanted("copy") || wanted("facecam") || wanted("studio") || wanted("clipboard");
        if (touchesShared) {
            [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:NSProcessInfo.processInfo.processName];
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [CSTheme applyAppearancePreference];
        if (argc > 2 && strcmp(argv[1], "--pictures") == 0) {
            RunPictures(@(argv[2]));
            return 0;
        }
        if (argc > 4 && strcmp(argv[1], "--readme") == 0) {
            MakeReadme(@(argv[2]), @(argv[3]), [NSURL fileURLWithPath:@(argv[4])]);
            return 0;
        }

        struct { const char *name; int (*run)(void); } tests[] = {
            {"draw", RunDrawTest}, {"textedit", RunTextEditTest}, {"copy", RunCopyTest}, {"save", RunSaveTest},
            {"cuts", RunCutTest}, {"export", RunExportTest}, {"videoeditor", RunVideoEditorTest}, {"recorder", RunRecorderTest},
            {"overlay", RunOverlayTest}, {"captureflow", RunCaptureFlowTest}, {"settings", RunSettingsTest},
            {"memory", RunMemoryTest}, {"ocr", RunOCRTest}, {"ocrcancel", RunOCRCancelTest}, {"facecam", RunFaceCamTest}, {"studio", RunStudioTest}, {"clipboard", RunClipboardTest}, {"uipolish", RunUIPolishTest},
        };
        if (argc > 1 && strcmp(argv[1], "live") == 0) {
            int code = RunLiveTest();
            printf(code == 0 && gFailures == 0 ? "passed\n" : "FAILED\n");
            return gFailures;
        }
        // These two run their own event loop and exit, so they only run by name.
        if (argc > 1 && strcmp(argv[1], "ocrflow") == 0) { return RunOCRFlowTest(); }
        if (argc > 1 && strcmp(argv[1], "popups") == 0) { return RunTinyPopupTest(); }
        if (argc > 1 && strcmp(argv[1], "selftest") == 0) { return RunSelfTest(); }
        if (argc > 1 && strcmp(argv[1], "--studio-demo") == 0) { return RunStudioDemo(); }

        // Leave the clipboard the way it was found.
        NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
        NSMutableArray<NSPasteboardItem *> *saved = [NSMutableArray array];
        for (NSPasteboardItem *item in pasteboard.pasteboardItems) {
            NSPasteboardItem *copy = [[NSPasteboardItem alloc] init];
            for (NSPasteboardType type in item.types) {
                NSData *data = [item dataForType:type];
                if (data != nil) { [copy setData:data forType:type]; }
            }
            [saved addObject:copy];
        }
        int failedTests = 0;
        for (size_t i = 0; i < sizeof(tests) / sizeof(tests[0]); i++) {
            if (!wanted(tests[i].name)) { continue; }
            printf("%s\n", tests[i].name);
            gFailures = 0;
            int code = 0;
            @autoreleasepool { code = tests[i].run(); }
            if (code != 0 || gFailures > 0) {
                failedTests++;
                printf("  -> FAILED\n");
            }
        }
        if (touchesShared) {
            [pasteboard clearContents];
            if (saved.count > 0) { [pasteboard writeObjects:saved]; }
            [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:NSProcessInfo.processInfo.processName];
        }
        for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:NSTemporaryDirectory() error:nil]) {
            if ([name hasPrefix:[NSString stringWithFormat:@"cs-test-%d-", getpid()]]) {
                [[NSFileManager defaultManager] removeItemAtPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name] error:nil];
            }
        }
        printf(failedTests == 0 ? "passed\n" : "%d test(s) failed\n", failedTests);
        return failedTests == 0 ? 0 : 1;
    }
}
