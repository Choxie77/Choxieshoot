#import "ShortcutRecorderView.h"
#import "CSTheme.h"
#import <Carbon/Carbon.h>

@implementation ShortcutRecorderView {
    BOOL _recording;
    NSString *_complaint;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.focusRingType = NSFocusRingTypeNone;
        [self setAccessibilityRole:NSAccessibilityButtonRole];
    }
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }

- (void)setShortcut:(nullable CSShortcut *)shortcut {
    _shortcut = shortcut;
    [self setAccessibilityLabel:shortcut != nil ? [shortcut displayString] : @"No shortcut"];
    self.needsDisplay = YES;
}

- (void)setRecording:(BOOL)recording {
    _recording = recording;
    _complaint = nil;
    self.needsDisplay = YES;
}

- (void)mouseDown:(NSEvent *)event {
    [self.window makeFirstResponder:self];
    [self setRecording:YES];
}

- (BOOL)resignFirstResponder {
    [self setRecording:NO];
    return [super resignFirstResponder];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (!_recording) {
        return [super performKeyEquivalent:event];
    }
    [self record:event];
    return YES;
}

- (void)keyDown:(NSEvent *)event {
    if (_recording) {
        [self record:event];
    } else if (event.keyCode == kVK_Space || event.keyCode == kVK_Return) {
        [self setRecording:YES];
    } else {
        [super keyDown:event];
    }
}

- (void)record:(NSEvent *)event {
    UInt32 modifiers = [CSShortcut carbonModifiersFromEventFlags:event.modifierFlags];
    if (event.keyCode == kVK_Escape && modifiers == 0) {
        [self setRecording:NO];
        return;
    }
    CSShortcut *shortcut = nil;
    if (!((event.keyCode == kVK_Delete || event.keyCode == kVK_ForwardDelete) && modifiers == 0)) {
        shortcut = [CSShortcut shortcutWithKeyCode:event.keyCode modifiers:modifiers];
        if (![shortcut isValid]) {
            _complaint = @"Add ⌘, ⌥ or ⌃";
            self.needsDisplay = YES;
            return;
        }
    }
    [self setRecording:NO];
    self.shortcut = shortcut;
    if (self.onShortcutChange != nil) {
        self.onShortcutChange(shortcut);
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1.0, 1.0)
                                                         xRadius:CSRadiusMedium yRadius:CSRadiusMedium];
    [[CSTheme pillSurface] setFill];
    [path fill];
    if (_recording) {
        path.lineWidth = 2.0;
        [(_complaint != nil ? [CSTheme danger] : [CSTheme accent]) setStroke];
        [path stroke];
    }
    BOOL plain = !_recording && self.shortcut != nil;
    NSString *text = _recording ? (_complaint ?: @"Press keys…") : (self.shortcut != nil ? [self.shortcut displayString] : @"Not set");
    NSDictionary *attributes = @{
        NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:plain ? NSFontWeightMedium : NSFontWeightRegular],
        NSForegroundColorAttributeName: _complaint != nil ? [CSTheme danger] : (plain ? [CSTheme text] : [CSTheme mutedText]),
        NSKernAttributeName: @(plain ? 1.0 : 0.0)
    };
    NSSize size = [text sizeWithAttributes:attributes];
    [text drawAtPoint:NSMakePoint(round((NSWidth(self.bounds) - size.width) / 2.0), round((NSHeight(self.bounds) - size.height) / 2.0))
       withAttributes:attributes];
}

@end
