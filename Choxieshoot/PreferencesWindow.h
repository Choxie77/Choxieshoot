#import <Cocoa/Cocoa.h>
#import "CSShortcut.h"

NS_ASSUME_NONNULL_BEGIN

@protocol PreferencesWindowDelegate <NSObject>
/// Registers and stores a shortcut. On failure, leaves the old one in place and explains why.
- (BOOL)preferencesSetShortcut:(nullable CSShortcut *)shortcut forAction:(CSHotKeyAction)action error:(NSString * _Nonnull * _Nonnull)message;
/// The menu bar or Dock setting changed.
- (void)preferencesChanged;
- (void)preferencesAppearanceChanged;
- (void)preferencesClipboardSettingsChanged;
- (void)grantPermission:(nullable id)sender;
- (void)resetPermission:(nullable id)sender;
- (void)relaunch:(nullable id)sender;
@optional
- (void)preferencesToggleFullFrameFaceCam;
- (BOOL)preferencesIsFullFrameFaceCamRecording;
@end

@interface PreferencesWindow : NSPanel

- (instancetype)initWithDelegate:(id<PreferencesWindowDelegate>)delegate;
/// 0 General, 1 Screenshots, 2 Video, 3 Creator, 4 Library, 5 Shortcuts
- (void)showTab:(NSInteger)index;

@property (nonatomic, copy, nullable) void (^onClose)(void);

@end

NS_ASSUME_NONNULL_END
