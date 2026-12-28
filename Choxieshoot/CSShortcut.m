#import "CSShortcut.h"
#import <Carbon/Carbon.h>

static NSString *const kKeyCodeDefaultsKey = @"CSShortcutKeyCode";
static NSString *const kModifiersDefaultsKey = @"CSShortcutModifiers";

@implementation CSShortcut

+ (instancetype)defaultShortcut {
    return [self shortcutWithKeyCode:kVK_ANSI_2 modifiers:(cmdKey | shiftKey)];
}

+ (instancetype)shortcutWithKeyCode:(unsigned short)keyCode modifiers:(UInt32)modifiers {
    CSShortcut *shortcut = [[CSShortcut alloc] init];
    shortcut.keyCode = keyCode;
    shortcut.carbonModifiers = modifiers;
    return shortcut;
}

/// Area capture keeps the setting names of earlier versions, so existing shortcuts survive an update.
+ (NSString *)keyCodeNameForAction:(CSHotKeyAction)action {
    return action == CSHotKeyActionArea ? kKeyCodeDefaultsKey : [NSString stringWithFormat:@"%@%ld", kKeyCodeDefaultsKey, (long)action];
}

+ (NSString *)modifiersNameForAction:(CSHotKeyAction)action {
    return action == CSHotKeyActionArea ? kModifiersDefaultsKey : [NSString stringWithFormat:@"%@%ld", kModifiersDefaultsKey, (long)action];
}

+ (nullable instancetype)shortcutForAction:(CSHotKeyAction)action {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CSShortcut *fallback = nil;
    if (action == CSHotKeyActionArea) {
        fallback = [self defaultShortcut];
    } else if (action == CSHotKeyActionClipboardHistory) {
        fallback = [self shortcutWithKeyCode:kVK_ANSI_V modifiers:(controlKey | shiftKey)];
    }
    if ([defaults objectForKey:[self keyCodeNameForAction:action]] == nil) {
        return fallback;
    }
    NSInteger keyCode = [defaults integerForKey:[self keyCodeNameForAction:action]];
    if (keyCode < 0) {
        return nil;
    }
    CSShortcut *shortcut = [self shortcutWithKeyCode:(unsigned short)keyCode
                                           modifiers:(UInt32)[defaults integerForKey:[self modifiersNameForAction:action]]];
    return [shortcut isValid] ? shortcut : fallback;
}

+ (void)setShortcut:(nullable CSShortcut *)shortcut forAction:(CSHotKeyAction)action {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:shortcut != nil ? shortcut.keyCode : -1 forKey:[self keyCodeNameForAction:action]];
    [defaults setInteger:shortcut.carbonModifiers forKey:[self modifiersNameForAction:action]];
}

+ (NSString *)titleForAction:(CSHotKeyAction)action {
    switch (action) {
        case CSHotKeyActionArea: return @"Capture an area";
        case CSHotKeyActionFullScreen: return @"Capture the full screen";
        case CSHotKeyActionVideo: return @"Record a video";
        case CSHotKeyActionText: return @"Copy text from the screen";
        case CSHotKeyActionLastArea: return @"Capture the last area again";
        case CSHotKeyActionClipboardHistory: return @"Open clipboard history";
        case CSHotKeyActionOpenLibrary: return @"Open Studio Library";
        case CSHotKeyActionCount: break;
    }
    return @"";
}

- (NSString *)menuKeyEquivalent {
    NSString *name = [CSShortcut keyNameForKeyCode:self.keyCode];
    return name.length == 1 ? name.lowercaseString : @"";
}

- (NSEventModifierFlags)menuModifiers {
    NSEventModifierFlags flags = 0;
    if (self.carbonModifiers & cmdKey) flags |= NSEventModifierFlagCommand;
    if (self.carbonModifiers & optionKey) flags |= NSEventModifierFlagOption;
    if (self.carbonModifiers & controlKey) flags |= NSEventModifierFlagControl;
    if (self.carbonModifiers & shiftKey) flags |= NSEventModifierFlagShift;
    return flags;
}

- (BOOL)isValid {
    if ([CSShortcut isFunctionKeyCode:self.keyCode]) {
        return YES;
    }
    UInt32 required = cmdKey | optionKey | controlKey;
    return (self.carbonModifiers & required) != 0;
}

+ (UInt32)carbonModifiersFromEventFlags:(NSEventModifierFlags)flags {
    UInt32 modifiers = 0;
    if (flags & NSEventModifierFlagCommand) modifiers |= cmdKey;
    if (flags & NSEventModifierFlagOption) modifiers |= optionKey;
    if (flags & NSEventModifierFlagControl) modifiers |= controlKey;
    if (flags & NSEventModifierFlagShift) modifiers |= shiftKey;
    return modifiers;
}

+ (BOOL)isFunctionKeyCode:(unsigned short)keyCode {
    switch (keyCode) {
        case kVK_F1: case kVK_F2: case kVK_F3: case kVK_F4:
        case kVK_F5: case kVK_F6: case kVK_F7: case kVK_F8:
        case kVK_F9: case kVK_F10: case kVK_F11: case kVK_F12:
        case kVK_F13: case kVK_F14: case kVK_F15: case kVK_F16:
        case kVK_F17: case kVK_F18: case kVK_F19: case kVK_F20:
            return YES;
        default:
            return NO;
    }
}

- (NSString *)displayString {
    NSMutableString *string = [NSMutableString string];
    if (self.carbonModifiers & controlKey) [string appendString:@"⌃"];
    if (self.carbonModifiers & optionKey) [string appendString:@"⌥"];
    if (self.carbonModifiers & shiftKey) [string appendString:@"⇧"];
    if (self.carbonModifiers & cmdKey) [string appendString:@"⌘"];
    [string appendString:[CSShortcut keyNameForKeyCode:self.keyCode]];
    return string;
}

+ (NSString *)keyNameForKeyCode:(unsigned short)keyCode {
    switch (keyCode) {
        case kVK_ANSI_A: return @"A";
        case kVK_ANSI_B: return @"B";
        case kVK_ANSI_C: return @"C";
        case kVK_ANSI_D: return @"D";
        case kVK_ANSI_E: return @"E";
        case kVK_ANSI_F: return @"F";
        case kVK_ANSI_G: return @"G";
        case kVK_ANSI_H: return @"H";
        case kVK_ANSI_I: return @"I";
        case kVK_ANSI_J: return @"J";
        case kVK_ANSI_K: return @"K";
        case kVK_ANSI_L: return @"L";
        case kVK_ANSI_M: return @"M";
        case kVK_ANSI_N: return @"N";
        case kVK_ANSI_O: return @"O";
        case kVK_ANSI_P: return @"P";
        case kVK_ANSI_Q: return @"Q";
        case kVK_ANSI_R: return @"R";
        case kVK_ANSI_S: return @"S";
        case kVK_ANSI_T: return @"T";
        case kVK_ANSI_U: return @"U";
        case kVK_ANSI_V: return @"V";
        case kVK_ANSI_W: return @"W";
        case kVK_ANSI_X: return @"X";
        case kVK_ANSI_Y: return @"Y";
        case kVK_ANSI_Z: return @"Z";
        case kVK_ANSI_0: return @"0";
        case kVK_ANSI_1: return @"1";
        case kVK_ANSI_2: return @"2";
        case kVK_ANSI_3: return @"3";
        case kVK_ANSI_4: return @"4";
        case kVK_ANSI_5: return @"5";
        case kVK_ANSI_6: return @"6";
        case kVK_ANSI_7: return @"7";
        case kVK_ANSI_8: return @"8";
        case kVK_ANSI_9: return @"9";
        case kVK_Space: return @"Space";
        case kVK_Return: return @"Return";
        case kVK_Tab: return @"Tab";
        case kVK_Escape: return @"Esc";
        case kVK_Delete: return @"⌫";
        case kVK_ForwardDelete: return @"⌦";
        case kVK_LeftArrow: return @"←";
        case kVK_RightArrow: return @"→";
        case kVK_UpArrow: return @"↑";
        case kVK_DownArrow: return @"↓";
        case kVK_Home: return @"Home";
        case kVK_End: return @"End";
        case kVK_PageUp: return @"Page Up";
        case kVK_PageDown: return @"Page Down";
        case kVK_ANSI_Minus: return @"-";
        case kVK_ANSI_Equal: return @"=";
        case kVK_ANSI_LeftBracket: return @"[";
        case kVK_ANSI_RightBracket: return @"]";
        case kVK_ANSI_Backslash: return @"\\";
        case kVK_ANSI_Semicolon: return @";";
        case kVK_ANSI_Quote: return @"'";
        case kVK_ANSI_Comma: return @",";
        case kVK_ANSI_Period: return @".";
        case kVK_ANSI_Slash: return @"/";
        case kVK_ANSI_Grave: return @"`";
        case kVK_F1: return @"F1";
        case kVK_F2: return @"F2";
        case kVK_F3: return @"F3";
        case kVK_F4: return @"F4";
        case kVK_F5: return @"F5";
        case kVK_F6: return @"F6";
        case kVK_F7: return @"F7";
        case kVK_F8: return @"F8";
        case kVK_F9: return @"F9";
        case kVK_F10: return @"F10";
        case kVK_F11: return @"F11";
        case kVK_F12: return @"F12";
        case kVK_F13: return @"F13";
        case kVK_F14: return @"F14";
        case kVK_F15: return @"F15";
        case kVK_F16: return @"F16";
        case kVK_F17: return @"F17";
        case kVK_F18: return @"F18";
        case kVK_F19: return @"F19";
        case kVK_F20: return @"F20";
        default:
            return [NSString stringWithFormat:@"Key %d", keyCode];
    }
}

@end
