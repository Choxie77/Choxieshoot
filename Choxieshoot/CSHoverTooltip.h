#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Lightweight, zero-blur-IOSurface hover explainer manager.
/// Shows a clean card explaining any tool or icon after the cursor rests on it for `hoverDelay` seconds (default 1.2s),
/// or immediately on right-click.
@interface CSHoverTooltipManager : NSObject

+ (instancetype)sharedManager;

/// Delay in seconds before showing the explainer card (defaults to 1.2).
@property (nonatomic) NSTimeInterval hoverDelay;

/// Registers a view (button, slider, color well, pill) with a title, optional shortcut badge, and explanation.
/// Automatically clears the native NSView toolTip so macOS doesn't flash a duplicate tooltip early.
- (void)registerView:(NSView *)view
               title:(NSString *)title
            shortcut:(nullable NSString *)shortcut
         explanation:(NSString *)explanation;

/// Triggers/maintains a hover timer for a custom-drawn region inside a view (e.g. SelectionWindow pills).
- (void)hoverRegionWithIdentifier:(NSString *)identifier
                       screenRect:(NSRect)anchorScreenRect
                         inWindow:(NSWindow *)window
                            title:(NSString *)title
                         shortcut:(nullable NSString *)shortcut
                      explanation:(NSString *)explanation;

/// Immediately shows the explainer card for a custom-drawn region (used on right-click).
- (void)showRegionImmediatelyWithIdentifier:(NSString *)identifier
                                 screenRect:(NSRect)anchorScreenRect
                                   inWindow:(NSWindow *)window
                                      title:(NSString *)title
                                   shortcut:(nullable NSString *)shortcut
                                explanation:(NSString *)explanation;

/// Cancels any pending hover timer and hides the card if visible.
- (void)cancelHover;

/// Immediately hides the card without waiting.
- (void)hideImmediately;

/// Testing helpers & state
@property (nonatomic, readonly) BOOL isTooltipVisible;
@property (nonatomic, readonly) BOOL isPinnedByRightClick;
@property (nonatomic, readonly, nullable) NSString *visibleTooltipTitle;
@property (nonatomic, readonly, nullable) NSString *visibleTooltipExplanation;
- (void)simulateHoverOnViewForTesting:(NSView *)view;
- (BOOL)simulateRightClickOnViewForTesting:(NSView *)view;
- (BOOL)simulateEventAtScreenPointForTesting:(NSPoint)screenPoint
                                    inWindow:(nullable NSWindow *)window
                                  rightClick:(BOOL)rightClick;

@end

NS_ASSUME_NONNULL_END
