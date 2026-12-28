#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSClipboardItemKind) {
    CSClipboardItemKindText = 0,
    CSClipboardItemKindImage = 1,
    CSClipboardItemKindFile = 2
};

/// Lightweight metadata-only representation of a clipboard entry.
/// Never keeps full NSImage or large text/binary payloads resident in memory.
@interface CSClipboardItem : NSObject

@property (nonatomic, copy) NSString *itemID;
@property (nonatomic) CSClipboardItemKind kind;
@property (nonatomic, copy) NSString *previewText;
@property (nonatomic, copy) NSString *contentHash;
@property (nonatomic) unsigned long long byteSize;
@property (nonatomic) NSUInteger pixelWidth;
@property (nonatomic) NSUInteger pixelHeight;
@property (nonatomic) NSTimeInterval createdAt;
@property (nonatomic, copy) NSString *sourceApp;
@property (nonatomic, copy, nullable) NSString *payloadFilename;
@property (nonatomic, copy, nullable) NSString *inlineText;
@property (nonatomic, copy, nullable) NSString *thumbFilename;
@property (nonatomic, copy, nullable) NSString *filePath;

@property (nonatomic, readonly) BOOL isVideoFile;
@property (nonatomic, readonly) BOOL isImageOrVideo;

@end

/// Ultra-lightweight, disk-backed clipboard history manager with strict retention limits,
/// deduplication, password-manager privacy filtering, and zero resident image caching.
@interface CSClipboardHistory : NSObject

+ (instancetype)sharedHistory;

@property (nonatomic, readonly) BOOL isMonitoring;
@property (nonatomic, readonly) NSURL *storageRoot;

- (void)startMonitoring;
- (void)stopMonitoring;
- (void)applySettings;
- (void)handleAppWillTerminate;

/// Prunes expired/overflow entries and returns a lightweight metadata snapshot (newest first).
- (NSArray<CSClipboardItem *> *)items;
- (unsigned long long)totalDiskBytes;

/// Records the contents of `pasteboard`. Set `sync` to YES in automated tests.
- (BOOL)recordPasteboard:(NSPasteboard *)pasteboard synchronous:(BOOL)sync;

/// Restores the item's payload to the general pasteboard without duplicating it in history.
- (BOOL)copyItemToPasteboard:(CSClipboardItem *)item;

/// Loads thumbnail/full payloads directly from disk on demand (never cached in memory).
- (nullable NSImage *)loadThumbnailForItem:(CSClipboardItem *)item;
- (nullable NSImage *)loadFullImageForItem:(CSClipboardItem *)item;
- (nullable NSString *)loadFullTextForItem:(CSClipboardItem *)item;

/// Promotes an image or video clipboard item into the persistent Studio Library as pinned.
- (nullable NSString *)saveItemToLibrary:(CSClipboardItem *)item error:(NSError * _Nullable * _Nullable)error;

- (void)removeItemWithID:(NSString *)itemID;
- (void)clearAll;

/// Clears in-memory items and deletes all files inside the test storage directory.
- (void)resetForTesting;

/// Human-readable retention label for UI badges (e.g. "15m", "24h", "Session").
+ (NSString *)shortLabelForRetentionMinutes:(NSInteger)minutes;

@end

NS_ASSUME_NONNULL_END
