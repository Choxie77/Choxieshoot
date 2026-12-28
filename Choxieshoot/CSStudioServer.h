#import <Cocoa/Cocoa.h>
#import "VideoEditorEngine.h"

NS_ASSUME_NONNULL_BEGIN

/// Lazy-started local HTTP server that serves the Choxieshoot Browser Studio (Photo + Video editors)
/// and read-only LAN share links. Binds no socket until the user opens a capture in the browser.
@interface CSStudioServer : NSObject

+ (instancetype)sharedServer;

@property (nonatomic, readonly) BOOL isRunning;
@property (nonatomic, readonly) uint16_t port;
@property (nonatomic, readonly, nullable) NSURL *baseURL;
@property (nonatomic, readonly, nullable) NSURL *libraryURL;
@property (nonatomic, readonly, nullable) NSString *localNetworkIP;

- (BOOL)ensureStartedWithError:(NSError * _Nullable * _Nullable)error;
- (void)stop;

/// Creates a Photo Studio session from an NSImage and returns http://127.0.0.1:<port>/studio/<id>.
- (nullable NSURL *)createPhotoSessionWithImage:(NSImage *)image
                                          title:(nullable NSString *)title
                                          error:(NSError * _Nullable * _Nullable)error;

/// Creates a Video Studio session from a local MP4/MOV URL and returns http://127.0.0.1:<port>/studio/<id>.
- (nullable NSURL *)createVideoSessionWithURL:(NSURL *)videoURL
                                        title:(nullable NSString *)title
                                         edit:(nullable CSVideoEdit *)edit
                                        error:(NSError * _Nullable * _Nullable)error;

/// Saves a photo directly into the persistent Library without starting the HTTP server. Returns session ID.
- (nullable NSString *)savePhotoToLibrary:(NSImage *)image
                                    title:(nullable NSString *)title
                                   pinned:(BOOL)pinned
                                    error:(NSError * _Nullable * _Nullable)error;

/// Saves a video directly into the persistent Library without starting the HTTP server. Returns session ID.
- (nullable NSString *)saveVideoToLibrary:(NSURL *)videoURL
                                    title:(nullable NSString *)title
                                     edit:(nullable CSVideoEdit *)edit
                                   pinned:(BOOL)pinned
                                    error:(NSError * _Nullable * _Nullable)error;

/// Counts valid sessions in the Library and optionally returns their total disk size in bytes.
- (NSUInteger)librarySessionCountAndTotalBytes:(unsigned long long * _Nullable)outBytes;

/// Deletes unpinned Library sessions older than CSLibraryRetentionDaysKey (0 = never).
- (NSUInteger)cleanExpiredLibrarySessions;

/// Deletes all unpinned Library sessions.
- (NSUInteger)cleanUnpinnedLibrarySessions;

/// Returns the random read-only share token used by /view/<shareToken>.
- (nullable NSString *)shareTokenForSessionID:(NSString *)sessionID;

@end

NS_ASSUME_NONNULL_END
