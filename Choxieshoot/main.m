#import <Cocoa/Cocoa.h>
#import "AppDelegate.h"
#import "TextRecognizer.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        // Text recognition runs in a short-lived copy of the app, so the memory Vision needs goes back to macOS
        // the moment it is done.
        if (argc > 2 && strcmp(argv[1], "--ocr-worker") == 0) {
            return [TextRecognizer runOCRWorkerWithImagePath:[NSString stringWithUTF8String:argv[2]]];
        }
        static AppDelegate *delegate = nil;
        delegate = [[AppDelegate alloc] init];
        [NSApplication sharedApplication].delegate = delegate;
        [NSApp run];
    }
    return 0;
}
