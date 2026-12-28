#import "CSStudioServer.h"
#import "CSImageOutput.h"
#import "ChoxieshootPreferences.h"
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <Speech/Speech.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <sys/time.h>
#import <unistd.h>

static const size_t kMaxRequestBodyBytes = 150 * 1024 * 1024;
static const size_t kMaxHeaderBytes = 64 * 1024;
static const size_t kStreamChunkBytes = 64 * 1024;

static BOOL IsTestMode(void) {
    return getenv("CS_TEST_MODE") != NULL;
}

static NSError *StudioError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.choxieshoot.studio"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static NSString *Base64URLEncode(NSData *data) {
    NSString *b64 = [data base64EncodedStringWithOptions:0];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"=" withString:@""];
    return b64;
}

static NSString *BuildPublicWatchURL(NSString *directURL, NSDictionary *meta, NSString *expiresISO, NSString *provider) {
    static NSString *const kWatchBase = @"https://choxie77.github.io/Choxieshoot/watch/#v1.";
    NSMutableDictionary *payload = [NSMutableDictionary dictionary];
    payload[@"u"] = directURL ?: @"";
    payload[@"k"] = [meta[@"kind"] isEqualToString:@"video"] ? @"video" : @"photo";
    NSString *title = [meta[@"title"] isKindOfClass:[NSString class]] ? meta[@"title"] : @"Shared Capture";
    if (title.length > 120) title = [title substringToIndex:120];
    payload[@"t"] = title;
    if (expiresISO.length > 0) payload[@"e"] = expiresISO;
    if (provider.length > 0) payload[@"p"] = provider;
    if ([meta[@"width"] integerValue] > 0) payload[@"w"] = meta[@"width"];
    if ([meta[@"height"] integerValue] > 0) payload[@"h"] = meta[@"height"];
    if ([meta[@"duration"] doubleValue] > 0) {
        payload[@"d"] = @(round([meta[@"duration"] doubleValue] * 10.0) / 10.0);
    }

    NSArray *chapters = [meta[@"chapters"] isKindOfClass:[NSArray class]] ? meta[@"chapters"] : nil;
    if (chapters.count > 0) {
        NSMutableArray *compactCh = [NSMutableArray array];
        for (NSDictionary *ch in chapters) {
            if (![ch isKindOfClass:[NSDictionary class]]) continue;
            if (compactCh.count >= 40) break;
            double t = round([ch[@"time"] doubleValue] * 10.0) / 10.0;
            NSString *ct = [ch[@"title"] isKindOfClass:[NSString class]] ? ch[@"title"] : @"Chapter";
            if (ct.length > 64) ct = [ct substringToIndex:64];
            [compactCh addObject:@[@(t), ct]];
        }
        if (compactCh.count > 0) payload[@"ch"] = compactCh;
    }

    NSArray *transcript = [meta[@"transcript"] isKindOfClass:[NSArray class]] ? meta[@"transcript"] : nil;
    if (transcript.count > 0) {
        NSMutableArray *compactTr = [NSMutableArray array];
        for (NSDictionary *seg in transcript) {
            if (![seg isKindOfClass:[NSDictionary class]]) continue;
            double s = round([seg[@"start"] doubleValue] * 10.0) / 10.0;
            double e = round([seg[@"end"] doubleValue] * 10.0) / 10.0;
            NSString *txt = [seg[@"text"] isKindOfClass:[NSString class]] ? seg[@"text"] : @"";
            if (txt.length == 0) continue;
            [compactTr addObject:@[@(s), @(e), txt]];
            payload[@"tr"] = compactTr;
            NSData *probe = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
            if (probe.length > 3200) {
                [compactTr removeLastObject];
                if (compactTr.count > 0) payload[@"tr"] = compactTr;
                else [payload removeObjectForKey:@"tr"];
                break;
            }
        }
    }

    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (jsonData.length == 0) {
        return directURL;
    }
    return [kWatchBase stringByAppendingString:Base64URLEncode(jsonData)];
}

static NSString *RewriteTmpfilesToDirectURL(NSString *url) {
    NSString *https = [url stringByReplacingOccurrencesOfString:@"http://" withString:@"https://"];
    NSURLComponents *comps = [NSURLComponents componentsWithString:https];
    if (comps == nil || ![comps.host.lowercaseString isEqualToString:@"tmpfiles.org"]) {
        return https;
    }
    NSString *path = comps.path ?: @"";
    if ([path hasPrefix:@"/dl/"]) {
        return https;
    }
    if ([path hasPrefix:@"/"]) {
        comps.path = [@"/dl" stringByAppendingString:path];
        return comps.string ?: https;
    }
    return https;
}

static NSString *RandomToken(NSUInteger length) {
    static NSString *const alphabet = @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    NSMutableString *s = [NSMutableString stringWithCapacity:length];
    for (NSUInteger i = 0; i < length; i++) {
        uint32_t idx = arc4random_uniform((uint32_t)alphabet.length);
        [s appendFormat:@"%C", [alphabet characterAtIndex:idx]];
    }
    return s;
}

static NSString *MimeTypeForExtension(NSString *ext) {
    NSString *e = ext.lowercaseString;
    if ([e isEqualToString:@"html"] || [e isEqualToString:@"htm"]) return @"text/html; charset=utf-8";
    if ([e isEqualToString:@"css"]) return @"text/css; charset=utf-8";
    if ([e isEqualToString:@"js"] || [e isEqualToString:@"mjs"]) return @"application/javascript; charset=utf-8";
    if ([e isEqualToString:@"json"]) return @"application/json; charset=utf-8";
    if ([e isEqualToString:@"svg"]) return @"image/svg+xml";
    if ([e isEqualToString:@"png"]) return @"image/png";
    if ([e isEqualToString:@"jpg"] || [e isEqualToString:@"jpeg"]) return @"image/jpeg";
    if ([e isEqualToString:@"webp"]) return @"image/webp";
    if ([e isEqualToString:@"gif"]) return @"image/gif";
    if ([e isEqualToString:@"mp4"] || [e isEqualToString:@"m4v"]) return @"video/mp4";
    if ([e isEqualToString:@"mov"]) return @"video/quicktime";
    if ([e isEqualToString:@"webm"]) return @"video/webm";
    if ([e isEqualToString:@"ico"]) return @"image/x-icon";
    return @"application/octet-stream";
}

static NSString *HTTPStatusText(NSInteger status) {
    switch (status) {
        case 200: return @"OK";
        case 204: return @"No Content";
        case 206: return @"Partial Content";
        case 400: return @"Bad Request";
        case 403: return @"Forbidden";
        case 404: return @"Not Found";
        case 405: return @"Method Not Allowed";
        case 413: return @"Payload Too Large";
        case 416: return @"Range Not Satisfiable";
        case 500: return @"Internal Server Error";
        case 502: return @"Bad Gateway";
        default: return @"OK";
    }
}

static BOOL SendAll(int fd, const void *bytes, size_t length) {
    const uint8_t *ptr = (const uint8_t *)bytes;
    size_t sent = 0;
    while (sent < length) {
        ssize_t n = send(fd, ptr + sent, length - sent, 0);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            return NO;
        }
        sent += (size_t)n;
    }
    return YES;
}

static void SendResponse(int fd, NSInteger status, NSString *contentType, NSData * _Nullable body,
                         BOOL headOnly, NSDictionary<NSString *, NSString *> * _Nullable extraHeaders) {
    NSMutableString *header = [NSMutableString stringWithFormat:@"HTTP/1.1 %ld %@\r\n", (long)status, HTTPStatusText(status)];
    [header appendFormat:@"Content-Type: %@\r\n", contentType];
    [header appendFormat:@"Content-Length: %lu\r\n", (unsigned long)body.length];
    [header appendString:@"Cache-Control: no-store\r\n"];
    [header appendString:@"X-Content-Type-Options: nosniff\r\n"];
    [header appendString:@"Connection: close\r\n"];
    [extraHeaders enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
        [header appendFormat:@"%@: %@\r\n", k, v];
    }];
    [header appendString:@"\r\n"];
    NSData *headerData = [header dataUsingEncoding:NSUTF8StringEncoding];
    SendAll(fd, headerData.bytes, headerData.length);
    if (!headOnly && body.length > 0) {
        SendAll(fd, body.bytes, body.length);
    }
}

static void SendJSON(int fd, NSInteger status, id object, BOOL headOnly) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil] ?: [NSData data];
    SendResponse(fd, status, @"application/json; charset=utf-8", data, headOnly, nil);
}

static void SendJSONError(int fd, NSInteger status, NSString *message) {
    SendJSON(fd, status, @{@"ok": @NO, @"error": message ?: @"Error"}, NO);
}

static NSDictionary<NSString *, NSString *> *ParseQueryString(NSString * _Nullable query) {
    NSMutableDictionary<NSString *, NSString *> *dict = [NSMutableDictionary dictionary];
    if (query.length == 0) return dict;
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        if (pair.length == 0) continue;
        NSRange eq = [pair rangeOfString:@"="];
        if (eq.location == NSNotFound) {
            NSString *k = [[pair stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByRemovingPercentEncoding] ?: pair;
            dict[k] = @"";
        } else {
            NSString *k = [[pair substringToIndex:eq.location] stringByReplacingOccurrencesOfString:@"+" withString:@" "];
            NSString *v = [[pair substringFromIndex:eq.location + 1] stringByReplacingOccurrencesOfString:@"+" withString:@" "];
            dict[k.stringByRemovingPercentEncoding ?: k] = v.stringByRemovingPercentEncoding ?: v;
        }
    }
    return dict;
}

static BOOL StreamFileWithRange(int fd, NSURL *fileURL, NSString *contentType,
                                NSString * _Nullable rangeHeader, BOOL headOnly, BOOL asDownload, NSString * _Nullable downloadName) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *attrs = [fm attributesOfItemAtPath:fileURL.path error:nil];
    if (attrs == nil) {
        SendJSONError(fd, 404, @"Media file not found.");
        return NO;
    }
    unsigned long long fileSize = [attrs fileSize];
    unsigned long long start = 0;
    unsigned long long end = fileSize > 0 ? fileSize - 1 : 0;
    BOOL isPartial = NO;

    if (rangeHeader.length > 0 && [rangeHeader.lowercaseString hasPrefix:@"bytes="] && fileSize > 0) {
        NSString *spec = [[rangeHeader substringFromIndex:6] componentsSeparatedByString:@","].firstObject;
        spec = [spec stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSRange dash = [spec rangeOfString:@"-"];
        if (dash.location != NSNotFound) {
            NSString *startStr = [spec substringToIndex:dash.location];
            NSString *endStr = [spec substringFromIndex:dash.location + 1];
            if (startStr.length == 0 && endStr.length > 0) {
                unsigned long long suffix = strtoull(endStr.UTF8String, NULL, 10);
                if (suffix == 0) {
                    SendResponse(fd, 416, @"text/plain", nil, YES, @{@"Content-Range": [NSString stringWithFormat:@"bytes */%llu", fileSize]});
                    return NO;
                }
                start = suffix >= fileSize ? 0 : fileSize - suffix;
                end = fileSize - 1;
                isPartial = YES;
            } else {
                start = strtoull(startStr.UTF8String, NULL, 10);
                end = endStr.length > 0 ? strtoull(endStr.UTF8String, NULL, 10) : (fileSize - 1);
                if (start >= fileSize || start > end) {
                    SendResponse(fd, 416, @"text/plain", nil, YES, @{@"Content-Range": [NSString stringWithFormat:@"bytes */%llu", fileSize]});
                    return NO;
                }
                if (end >= fileSize) end = fileSize - 1;
                isPartial = YES;
            }
        }
    }

    unsigned long long contentLength = fileSize == 0 ? 0 : (end - start + 1);
    NSInteger status = isPartial ? 206 : 200;
    NSMutableString *header = [NSMutableString stringWithFormat:@"HTTP/1.1 %ld %@\r\n", (long)status, HTTPStatusText(status)];
    [header appendFormat:@"Content-Type: %@\r\n", contentType];
    [header appendFormat:@"Content-Length: %llu\r\n", contentLength];
    [header appendString:@"Accept-Ranges: bytes\r\n"];
    [header appendString:@"Cache-Control: no-store\r\n"];
    [header appendString:@"X-Content-Type-Options: nosniff\r\n"];
    if (isPartial) {
        [header appendFormat:@"Content-Range: bytes %llu-%llu/%llu\r\n", start, end, fileSize];
    }
    if (asDownload && downloadName.length > 0) {
        NSString *safeName = [downloadName stringByReplacingOccurrencesOfString:@"\"" withString:@""];
        [header appendFormat:@"Content-Disposition: attachment; filename=\"%@\"\r\n", safeName];
    }
    [header appendString:@"Connection: close\r\n\r\n"];
    NSData *headerData = [header dataUsingEncoding:NSUTF8StringEncoding];
    if (!SendAll(fd, headerData.bytes, headerData.length)) {
        return NO;
    }
    if (headOnly || contentLength == 0) {
        return YES;
    }

    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:fileURL.path];
    if (handle == nil) {
        return NO;
    }
    [handle seekToFileOffset:start];
    unsigned long long remaining = contentLength;
    while (remaining > 0) {
        @autoreleasepool {
            size_t toRead = (size_t)MIN(remaining, (unsigned long long)kStreamChunkBytes);
            NSData *chunk = [handle readDataOfLength:toRead];
            if (chunk.length == 0) {
                break;
            }
            if (!SendAll(fd, chunk.bytes, chunk.length)) {
                break;
            }
            remaining -= chunk.length;
        }
    }
    [handle closeFile];
    return YES;
}

static NSString * _Nullable DetectLANIPv4(void) {
    struct ifaddrs *interfaces = NULL;
    if (getifaddrs(&interfaces) != 0) {
        return nil;
    }
    NSString *wifiIP = nil;
    NSString *otherIP = nil;
    for (struct ifaddrs *ifa = interfaces; ifa != NULL; ifa = ifa->ifa_next) {
        if (ifa->ifa_addr == NULL || ifa->ifa_addr->sa_family != AF_INET) continue;
        if ((ifa->ifa_flags & IFF_LOOPBACK) != 0 || (ifa->ifa_flags & IFF_UP) == 0) continue;
        char buf[INET_ADDRSTRLEN] = {0};
        struct sockaddr_in *sin = (struct sockaddr_in *)ifa->ifa_addr;
        if (inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf)) == NULL) continue;
        NSString *ip = @(buf);
        if ([ip hasPrefix:@"169.254."]) continue;
        NSString *name = @(ifa->ifa_name);
        if ([name isEqualToString:@"en0"]) {
            wifiIP = ip;
            break;
        } else if (otherIP == nil && [name hasPrefix:@"en"]) {
            otherIP = ip;
        }
    }
    freeifaddrs(interfaces);
    return wifiIP ?: otherIP;
}

static NSData * _Nullable PNGDataFromNSImage(NSImage *image, NSUInteger *outWidth, NSUInteger *outHeight) {
    CGImageRef cgImage = [image CGImageForProposedRect:NULL context:nil hints:nil];
    if (cgImage != NULL) {
        if (outWidth) *outWidth = CGImageGetWidth(cgImage);
        if (outHeight) *outHeight = CGImageGetHeight(cgImage);
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cgImage];
        return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    }
    NSData *tiff = [image TIFFRepresentation];
    NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:tiff];
    if (rep == nil) return nil;
    if (outWidth) *outWidth = (NSUInteger)rep.pixelsWide;
    if (outHeight) *outHeight = (NSUInteger)rep.pixelsHigh;
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

static NSDictionary *SerializeEdit(CSVideoEdit * _Nullable edit) {
    if (edit == nil) {
        return @{@"keptRanges": @[], @"cropRect": [NSNull null], @"rotation": @0, @"speed": @1.0, @"volume": @1.0, @"muted": @NO};
    }
    NSMutableArray *ranges = [NSMutableArray array];
    for (NSValue *v in edit.keptRanges) {
        CMTimeRange r = v.CMTimeRangeValue;
        double start = CMTimeGetSeconds(r.start);
        double end = CMTimeGetSeconds(CMTimeRangeGetEnd(r));
        if (isfinite(start) && isfinite(end) && end > start) {
            [ranges addObject:@{@"start": @(start), @"end": @(end)}];
        }
    }
    id crop = [NSNull null];
    if (!CGRectIsEmpty(edit.cropRect)) {
        crop = @{
            @"x": @(edit.cropRect.origin.x),
            @"y": @(edit.cropRect.origin.y),
            @"width": @(edit.cropRect.size.width),
            @"height": @(edit.cropRect.size.height)
        };
    }
    return @{
        @"keptRanges": ranges,
        @"cropRect": crop,
        @"rotation": @(edit.rotation),
        @"speed": @(edit.speed > 0 ? edit.speed : 1.0),
        @"volume": @(MIN(MAX(edit.volume, 0.0), 1.0)),
        @"muted": @(edit.muted)
    };
}

static CSVideoEdit *DeserializeEdit(NSDictionary *dict) {
    CSVideoEdit *edit = [[CSVideoEdit alloc] init];
    NSArray *ranges = [dict[@"keptRanges"] isKindOfClass:[NSArray class]] ? dict[@"keptRanges"] : @[];
    NSMutableArray<NSValue *> *kept = [NSMutableArray array];
    for (NSDictionary *item in ranges) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        double start = [item[@"start"] doubleValue];
        double end = [item[@"end"] doubleValue];
        if (isfinite(start) && isfinite(end) && end > start) {
            CMTimeRange tr = CMTimeRangeFromTimeToTime(CMTimeMakeWithSeconds(start, 60000), CMTimeMakeWithSeconds(end, 60000));
            [kept addObject:[NSValue valueWithCMTimeRange:tr]];
        }
    }
    edit.keptRanges = kept;
    if ([dict[@"cropRect"] isKindOfClass:[NSDictionary class]]) {
        NSDictionary *c = dict[@"cropRect"];
        CGRect rect = CGRectMake([c[@"x"] doubleValue], [c[@"y"] doubleValue], [c[@"width"] doubleValue], [c[@"height"] doubleValue]);
        if (rect.size.width >= 2 && rect.size.height >= 2) {
            edit.cropRect = rect;
        }
    }
    edit.rotation = [dict[@"rotation"] integerValue];
    double speed = [dict[@"speed"] doubleValue];
    edit.speed = (speed >= 0.25 && speed <= 4.0) ? (CGFloat)speed : 1.0;
    if (dict[@"volume"] != nil && [dict[@"volume"] respondsToSelector:@selector(doubleValue)]) {
        double vol = [dict[@"volume"] doubleValue];
        edit.volume = MIN(MAX(vol, 0.0), 1.0);
    } else {
        edit.volume = 1.0;
    }
    edit.muted = [dict[@"muted"] boolValue];
    return edit;
}

static NSString *SafeFileExtension(NSString * _Nullable raw, NSString *fallback) {
    NSString *ext = raw.lowercaseString;
    NSSet *allowed = [NSSet setWithArray:@[@"png", @"jpg", @"jpeg", @"webp", @"mp4", @"mov", @"webm", @"gif"]];
    if (ext.length > 0 && [allowed containsObject:ext]) {
        return [ext isEqualToString:@"jpeg"] ? @"jpg" : ext;
    }
    return fallback;
}

static NSData *BuildMultipartBody(NSString *boundary, NSDictionary<NSString *, NSString *> *fields,
                                  NSString *fileFieldName, NSString *fileName, NSString *mimeType, NSData *fileData) {
    NSMutableData *body = [NSMutableData data];
    [fields enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
        [body appendData:[[NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", boundary, k, v] dataUsingEncoding:NSUTF8StringEncoding]];
    }];
    [body appendData:[[NSString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"; filename=\"%@\"\r\nContent-Type: %@\r\n\r\n", boundary, fileFieldName, fileName, mimeType] dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:fileData];
    [body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    return body;
}

@implementation CSStudioServer {
    int _listenFD;
    uint16_t _port;
    dispatch_queue_t _acceptQueue;
    dispatch_queue_t _clientQueue;
    dispatch_source_t _acceptSource;
    BOOL _isRunning;
    NSURL *_sessionsRoot;
    NSMutableDictionary<NSString *, NSString *> *_tokenToSessionID;
}

+ (instancetype)sharedServer {
    static CSStudioServer *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[CSStudioServer alloc] init];
    });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _listenFD = -1;
        _acceptQueue = dispatch_queue_create("com.choxieshoot.studio.accept", DISPATCH_QUEUE_SERIAL);
        _clientQueue = dispatch_queue_create("com.choxieshoot.studio.clients", DISPATCH_QUEUE_CONCURRENT);
        _tokenToSessionID = [NSMutableDictionary dictionary];
        if (IsTestMode()) {
            _sessionsRoot = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"choxieshoot-studio-test" isDirectory:YES];
        } else {
            NSURL *appSupport = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory
                                                                       inDomains:NSUserDomainMask].firstObject;
            if (appSupport != nil) {
                _sessionsRoot = [[appSupport URLByAppendingPathComponent:@"Choxieshoot" isDirectory:YES]
                                 URLByAppendingPathComponent:@"Library" isDirectory:YES];
            } else {
                _sessionsRoot = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"Choxieshoot-Studio" isDirectory:YES];
            }
            [self migrateLegacyTempSessionsIfNeeded];
        }
    }
    return self;
}

- (void)migrateLegacyTempSessionsIfNeeded {
    NSURL *legacyRoot = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"Choxieshoot-Studio" isDirectory:YES];
    NSURL *targetRoot = _sessionsRoot;
    if ([legacyRoot.path isEqualToString:targetRoot.path]) {
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:legacyRoot.path]) {
            return;
        }
        NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:legacyRoot.path error:nil];
        if (entries.count == 0) {
            return;
        }
        [fm createDirectoryAtURL:targetRoot withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSString *entry in entries) {
            if ([entry hasPrefix:@"."]) continue;
            NSURL *src = [legacyRoot URLByAppendingPathComponent:entry isDirectory:YES];
            NSURL *dst = [targetRoot URLByAppendingPathComponent:entry isDirectory:YES];
            if (![fm fileExistsAtPath:dst.path]) {
                if (![fm moveItemAtURL:src toURL:dst error:nil]) {
                    if ([fm copyItemAtURL:src toURL:dst error:nil]) {
                        [fm removeItemAtURL:src error:nil];
                    }
                }
            }
        }
    });
}

- (void)dealloc {
    [self stop];
}

- (BOOL)isRunning {
    @synchronized(self) { return _isRunning; }
}

- (uint16_t)port {
    @synchronized(self) { return _port; }
}

- (nullable NSURL *)baseURL {
    uint16_t p = self.port;
    if (!self.isRunning || p == 0) return nil;
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u", p]];
}

- (nullable NSString *)localNetworkIP {
    return DetectLANIPv4();
}

- (void)cleanOldSessions {
    if (IsTestMode()) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
        [self cleanExpiredLibrarySessions];
    });
}

- (NSUInteger)librarySessionCountAndTotalBytes:(unsigned long long * _Nullable)outBytes {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:_sessionsRoot.path error:nil];
    NSUInteger count = 0;
    unsigned long long total = 0;
    for (NSString *dirName in dirs) {
        if ([dirName hasPrefix:@"."]) continue;
        NSDictionary *meta = [self readMetaForSessionID:dirName];
        if (meta == nil) continue;
        NSString *mediaFile = meta[@"mediaFile"];
        if (mediaFile.length == 0) continue;
        NSURL *dir = [self sessionDirForID:dirName];
        NSURL *mediaURL = [dir URLByAppendingPathComponent:mediaFile];
        NSDictionary *attrs = [fm attributesOfItemAtPath:mediaURL.path error:nil];
        if (attrs == nil) continue;
        count++;
        total += [attrs fileSize];
    }
    if (outBytes != NULL) {
        *outBytes = total;
    }
    return count;
}

- (BOOL)deleteSessionDirectoryForID:(NSString *)sessionID {
    if (sessionID.length == 0 || [sessionID containsString:@".."] || [sessionID containsString:@"/"]) {
        return NO;
    }
    @synchronized(self) {
        NSDictionary *meta = [self readMetaForSessionID:sessionID];
        NSString *tok = meta[@"shareToken"];
        if (tok != nil) {
            [_tokenToSessionID removeObjectForKey:tok];
        }
        NSURL *dir = [self sessionDirForID:sessionID];
        if (![[NSFileManager defaultManager] fileExistsAtPath:dir.path]) {
            return NO;
        }
        return [[NSFileManager defaultManager] removeItemAtURL:dir error:nil];
    }
}

- (NSUInteger)cleanExpiredLibrarySessions {
    NSInteger retentionDays = [CSPrefs integerForKey:CSLibraryRetentionDaysKey];
    if (retentionDays <= 0) {
        return 0;
    }
    NSTimeInterval maxAge = (NSTimeInterval)retentionDays * 86400.0;
    NSDate *now = [NSDate date];
    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:_sessionsRoot.path error:nil];
    NSUInteger deleted = 0;
    for (NSString *dirName in dirs) {
        if ([dirName hasPrefix:@"."]) continue;
        NSDictionary *meta = [self readMetaForSessionID:dirName];
        if (meta != nil && [meta[@"pinned"] boolValue]) {
            continue;
        }
        NSDate *refDate = nil;
        NSString *createdAt = [meta[@"createdAt"] isKindOfClass:[NSString class]] ? meta[@"createdAt"] : nil;
        if (createdAt.length > 0) {
            refDate = [iso dateFromString:createdAt];
        }
        if (refDate == nil) {
            NSURL *dir = [self sessionDirForID:dirName];
            [dir getResourceValue:&refDate forKey:NSURLContentModificationDateKey error:nil];
        }
        if (refDate != nil && [now timeIntervalSinceDate:refDate] > maxAge) {
            if ([self deleteSessionDirectoryForID:dirName]) {
                deleted++;
            }
        }
    }
    return deleted;
}

- (NSUInteger)cleanUnpinnedLibrarySessions {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:_sessionsRoot.path error:nil];
    NSUInteger deleted = 0;
    for (NSString *dirName in dirs) {
        if ([dirName hasPrefix:@"."]) continue;
        NSDictionary *meta = [self readMetaForSessionID:dirName];
        if (meta != nil && [meta[@"pinned"] boolValue]) {
            continue;
        }
        if ([self deleteSessionDirectoryForID:dirName]) {
            deleted++;
        }
    }
    return deleted;
}

- (BOOL)ensureStartedWithError:(NSError * _Nullable * _Nullable)error {
    @synchronized(self) {
        if (_isRunning && _listenFD >= 0) {
            return YES;
        }
        [[NSFileManager defaultManager] createDirectoryAtURL:_sessionsRoot withIntermediateDirectories:YES attributes:nil error:nil];
        [self cleanOldSessions];

        int fd = socket(AF_INET, SOCK_STREAM, 0);
        if (fd < 0) {
            if (error) *error = StudioError(1, @"Could not open local server socket.");
            return NO;
        }
        int yes = 1;
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));

        struct sockaddr_in addr;
        memset(&addr, 0, sizeof(addr));
        addr.sin_len = sizeof(addr);
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = htonl(INADDR_ANY);
        addr.sin_port = 0;

        if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
            close(fd);
            if (error) *error = StudioError(2, @"Could not bind local Studio server.");
            return NO;
        }
        socklen_t len = sizeof(addr);
        if (getsockname(fd, (struct sockaddr *)&addr, &len) != 0) {
            close(fd);
            if (error) *error = StudioError(3, @"Could not read local Studio port.");
            return NO;
        }
        if (listen(fd, 32) != 0) {
            close(fd);
            if (error) *error = StudioError(4, @"Could not listen on local Studio port.");
            return NO;
        }

        _listenFD = fd;
        _port = ntohs(addr.sin_port);
        _isRunning = YES;

        __weak typeof(self) weakSelf = self;
        dispatch_source_t src = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)fd, 0, _acceptQueue);
        dispatch_source_set_event_handler(src, ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil) return;
            [strongSelf acceptPendingConnections];
        });
        dispatch_source_set_cancel_handler(src, ^{
            close(fd);
        });
        _acceptSource = src;
        dispatch_resume(src);
        return YES;
    }
}

- (void)stop {
    @synchronized(self) {
        if (!_isRunning && _acceptSource == nil) {
            return;
        }
        _isRunning = NO;
        _port = 0;
        _listenFD = -1;
        if (_acceptSource != nil) {
            dispatch_source_t src = _acceptSource;
            _acceptSource = nil;
            dispatch_source_cancel(src);
        }
    }
}

- (void)acceptPendingConnections {
    int listenFD = -1;
    @synchronized(self) {
        if (!_isRunning || _listenFD < 0) return;
        listenFD = _listenFD;
    }
    struct sockaddr_in clientAddr;
    socklen_t clientLen = sizeof(clientAddr);
    int clientFD = accept(listenFD, (struct sockaddr *)&clientAddr, &clientLen);
    if (clientFD < 0) {
        return;
    }
    int yes = 1;
    setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    struct timeval tv;
    tv.tv_sec = 20;
    tv.tv_usec = 0;
    setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    uint32_t hostAddr = ntohl(clientAddr.sin_addr.s_addr);
    BOOL isLoopback = ((hostAddr >> 24) == 127);

    __weak typeof(self) weakSelf = self;
    dispatch_async(_clientQueue, ^{
        @autoreleasepool {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf handleClientSocket:clientFD isLoopback:isLoopback];
            }
            close(clientFD);
        }
    });
}

#pragma mark - Sessions

- (NSURL *)sessionDirForID:(NSString *)sessionID {
    return [_sessionsRoot URLByAppendingPathComponent:sessionID isDirectory:YES];
}

- (nullable NSMutableDictionary *)readMetaForSessionID:(NSString *)sessionID {
    if (sessionID.length == 0 || [sessionID containsString:@".."] || [sessionID containsString:@"/"]) return nil;
    NSURL *metaURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:@"meta.json"];
    NSData *data = [NSData dataWithContentsOfURL:metaURL];
    if (data == nil) return nil;
    NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [dict isKindOfClass:[NSDictionary class]] ? [dict mutableCopy] : nil;
}

- (BOOL)writeMeta:(NSDictionary *)meta forSessionID:(NSString *)sessionID {
    NSURL *metaURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:@"meta.json"];
    NSData *data = [NSJSONSerialization dataWithJSONObject:meta options:NSJSONWritingPrettyPrinted error:nil];
    if (data == nil) return NO;
    return [data writeToURL:metaURL options:NSDataWritingAtomic error:nil];
}

- (nullable NSURL *)libraryURL {
    return [self baseURL];
}

- (NSDictionary *)enrichedSessionJSON:(NSDictionary *)meta {
    NSMutableDictionary *out = [meta mutableCopy];
    NSString *sessionID = meta[@"id"] ?: @"";
    NSString *token = meta[@"shareToken"] ?: @"";
    uint16_t p = self.port;
    NSString *lanIP = DetectLANIPv4();
    out[@"localViewURL"] = [NSString stringWithFormat:@"http://127.0.0.1:%u/view/%@", p, token];
    out[@"lanURL"] = lanIP.length > 0 ? [NSString stringWithFormat:@"http://%@:%u/view/%@", lanIP, p, token] : out[@"localViewURL"];
    out[@"mediaURL"] = [NSString stringWithFormat:@"/api/media/%@", sessionID];
    out[@"thumbURL"] = [NSString stringWithFormat:@"/api/thumb/%@", sessionID];
    out[@"studioURL"] = [NSString stringWithFormat:@"/studio/%@", sessionID];
    out[@"saveFolderName"] = [CSPrefs saveFolder].lastPathComponent ?: @"Desktop";
    NSString *defaultExt = [CSPrefs imageExtension];
    out[@"defaultImageFormat"] = [defaultExt isEqualToString:@"heic"] ? @"jpg" : defaultExt;
    out[@"defaultImageQuality"] = @([CSPrefs imageQuality]);

    NSURL *mediaURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:meta[@"mediaFile"] ?: @""];
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:mediaURL.path error:nil];
    out[@"fileSize"] = attrs[NSFileSize] ?: @0;
    out[@"pinned"] = @([meta[@"pinned"] boolValue]);
    out[@"saved"] = @([meta[@"saved"] boolValue]);
    NSArray *chapters = [meta[@"chapters"] isKindOfClass:[NSArray class]] ? meta[@"chapters"] : @[];
    out[@"chapterCount"] = @(chapters.count);
    NSArray *transcript = [meta[@"transcript"] isKindOfClass:[NSArray class]] ? meta[@"transcript"] : @[];
    NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithCapacity:transcript.count];
    for (id seg in transcript) {
        if ([seg isKindOfClass:[NSDictionary class]] && [seg[@"text"] isKindOfClass:[NSString class]]) {
            [parts addObject:seg[@"text"]];
        }
    }
    NSString *joined = [parts componentsJoinedByString:@" "];
    out[@"transcriptText"] = joined;
    out[@"transcriptPreview"] = joined.length > 120 ? [[joined substringToIndex:120] stringByAppendingString:@"…"] : joined;
    return out;
}

- (nullable NSURL *)ensureThumbnailForSessionID:(NSString *)sessionID meta:(NSDictionary *)meta {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *dir = [self sessionDirForID:sessionID];
    NSURL *thumbURL = [dir URLByAppendingPathComponent:@"thumb.jpg"];
    if ([fm fileExistsAtPath:thumbURL.path]) {
        return thumbURL;
    }
    NSURL *mediaURL = [dir URLByAppendingPathComponent:meta[@"mediaFile"] ?: @""];
    if (![fm fileExistsAtPath:mediaURL.path]) {
        return nil;
    }
    CGImageRef cgImg = NULL;
    BOOL isVideo = [[meta[@"kind"] lowercaseString] isEqualToString:@"video"];
    if (isVideo) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:mediaURL options:nil];
        AVAssetImageGenerator *gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
        gen.appliesPreferredTrackTransform = YES;
        gen.maximumSize = CGSizeMake(640, 400);
        gen.requestedTimeToleranceBefore = CMTimeMake(1, 4);
        gen.requestedTimeToleranceAfter = CMTimeMake(1, 4);
        double dur = CMTimeGetSeconds(asset.duration);
        CMTime target = CMTimeMakeWithSeconds((isfinite(dur) && dur > 0.3) ? MIN(0.25, dur * 0.15) : 0.0, 600);
        cgImg = [gen copyCGImageAtTime:target actualTime:NULL error:nil];
        if (cgImg == NULL) {
            cgImg = [gen copyCGImageAtTime:kCMTimeZero actualTime:NULL error:nil];
        }
    } else {
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)mediaURL, NULL);
        if (src != NULL) {
            NSDictionary *opts = @{
                (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                (id)kCGImageSourceThumbnailMaxPixelSize: @640
            };
            cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
            CFRelease(src);
        }
    }
    if (cgImg == NULL) {
        return isVideo ? nil : mediaURL;
    }
    NSMutableData *jpegData = [NSMutableData data];
    CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)jpegData,
                                                                  (__bridge CFStringRef)@"public.jpeg", 1, NULL);
    BOOL ok = NO;
    if (dest != NULL) {
        CGImageDestinationAddImage(dest, cgImg, (__bridge CFDictionaryRef)@{
            (id)kCGImageDestinationLossyCompressionQuality: @0.84
        });
        ok = CGImageDestinationFinalize(dest);
        CFRelease(dest);
    }
    CGImageRelease(cgImg);
    if (ok && jpegData.length > 0 && [jpegData writeToURL:thumbURL options:NSDataWritingAtomic error:nil]) {
        return thumbURL;
    }
    return isVideo ? nil : mediaURL;
}

- (NSArray<NSDictionary *> *)allSessionsSorted {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:_sessionsRoot.path error:nil];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (NSString *dirName in dirs) {
        if ([dirName hasPrefix:@"."]) continue;
        NSDictionary *meta = [self readMetaForSessionID:dirName];
        if (meta == nil) continue;
        NSString *mediaFile = meta[@"mediaFile"];
        if (mediaFile.length == 0 || ![fm fileExistsAtPath:[[self sessionDirForID:dirName] URLByAppendingPathComponent:mediaFile].path]) {
            continue;
        }
        [items addObject:[self enrichedSessionJSON:meta]];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSString *da = [a[@"createdAt"] isKindOfClass:[NSString class]] ? a[@"createdAt"] : @"";
        NSString *db = [b[@"createdAt"] isKindOfClass:[NSString class]] ? b[@"createdAt"] : @"";
        return [db compare:da];
    }];
    return items;
}

- (nullable NSString *)shareTokenForSessionID:(NSString *)sessionID {
    return [self readMetaForSessionID:sessionID][@"shareToken"];
}

- (nullable NSString *)sessionIDForShareToken:(NSString *)token {
    if (token.length < 6 || [token containsString:@".."] || [token containsString:@"/"]) return nil;
    @synchronized(self) {
        NSString *cached = _tokenToSessionID[token];
        if (cached != nil) return cached;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = [fm contentsOfDirectoryAtPath:_sessionsRoot.path error:nil];
    for (NSString *dirName in dirs) {
        NSDictionary *meta = [self readMetaForSessionID:dirName];
        if ([meta[@"shareToken"] isEqualToString:token]) {
            @synchronized(self) { _tokenToSessionID[token] = dirName; }
            return dirName;
        }
    }
    return nil;
}

- (nullable NSString *)createPhotoSessionRecordWithImage:(NSImage *)image
                                                   title:(nullable NSString *)title
                                                   saved:(BOOL)saved
                                                  pinned:(BOOL)pinned
                                                   error:(NSError * _Nullable * _Nullable)error {
    NSUInteger w = 0, h = 0;
    NSData *png = PNGDataFromNSImage(image, &w, &h);
    if (png.length == 0) {
        if (error) *error = StudioError(10, @"Could not encode screenshot image.");
        return nil;
    }
    NSString *sessionID = [[NSUUID UUID].UUIDString substringToIndex:12].lowercaseString;
    NSString *shareToken = RandomToken(16);
    NSURL *dir = [self sessionDirForID:sessionID];
    if (![[NSFileManager defaultManager] createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }
    NSURL *mediaURL = [dir URLByAppendingPathComponent:@"source.png"];
    if (![png writeToURL:mediaURL options:NSDataWritingAtomic error:error]) {
        return nil;
    }
    NSString *nowISO = [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate date]];
    NSDictionary *meta = @{
        @"id": sessionID,
        @"kind": @"photo",
        @"title": title.length > 0 ? title : @"Screenshot",
        @"createdAt": nowISO,
        @"mediaFile": @"source.png",
        @"mediaMime": @"image/png",
        @"width": @(w),
        @"height": @(h),
        @"duration": @0,
        @"fps": @0,
        @"hasAudio": @NO,
        @"saved": @(saved),
        @"pinned": @(pinned),
        @"shareToken": shareToken,
        @"publicURL": [NSNull null],
        @"publicExpiresAt": [NSNull null],
        @"publicProvider": [NSNull null],
        @"chapters": @[],
        @"transcript": @[],
        @"overlays": @[],
        @"initialEdit": [NSNull null]
    };
    @synchronized(self) {
        if (![self writeMeta:meta forSessionID:sessionID]) {
            if (error) *error = StudioError(11, @"Could not save Studio session metadata.");
            return nil;
        }
        _tokenToSessionID[shareToken] = sessionID;
    }
    if (saved) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            [self ensureThumbnailForSessionID:sessionID meta:meta];
        });
    }
    return sessionID;
}

- (nullable NSURL *)createPhotoSessionWithImage:(NSImage *)image
                                          title:(nullable NSString *)title
                                          error:(NSError * _Nullable * _Nullable)error {
    if (![self ensureStartedWithError:error]) {
        return nil;
    }
    NSString *sessionID = [self createPhotoSessionRecordWithImage:image title:title saved:NO pinned:NO error:error];
    if (sessionID == nil) {
        return nil;
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/studio/%@", self.port, sessionID]];
}

- (nullable NSString *)savePhotoToLibrary:(NSImage *)image
                                    title:(nullable NSString *)title
                                   pinned:(BOOL)pinned
                                    error:(NSError * _Nullable * _Nullable)error {
    return [self createPhotoSessionRecordWithImage:image title:title saved:YES pinned:pinned error:error];
}

- (nullable NSString *)createVideoSessionRecordWithURL:(NSURL *)videoURL
                                                 title:(nullable NSString *)title
                                                  edit:(nullable CSVideoEdit *)edit
                                                 saved:(BOOL)saved
                                                pinned:(BOOL)pinned
                                                 error:(NSError * _Nullable * _Nullable)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:videoURL.path]) {
        if (error) *error = StudioError(12, @"Video file could not be found.");
        return nil;
    }
    NSString *sessionID = [[NSUUID UUID].UUIDString substringToIndex:12].lowercaseString;
    NSString *shareToken = RandomToken(16);
    NSURL *dir = [self sessionDirForID:sessionID];
    if (![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }
    NSString *ext = videoURL.pathExtension.lowercaseString;
    if (ext.length == 0) ext = @"mp4";
    NSString *mediaFile = [NSString stringWithFormat:@"source.%@", ext];
    NSURL *destURL = [dir URLByAppendingPathComponent:mediaFile];
    // Try hard link first (instant, zero extra disk space, survives temp unlink), fall back to copy.
    if (![fm linkItemAtURL:videoURL toURL:destURL error:nil]) {
        if (![fm copyItemAtURL:videoURL toURL:destURL error:error]) {
            return nil;
        }
    }

    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:destURL options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
    CGSize size = [VideoEditorEngine displaySizeOfAsset:asset];
    AVAssetTrack *videoTrack = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    double duration = CMTimeGetSeconds(asset.duration);
    double fps = (videoTrack != nil && videoTrack.nominalFrameRate > 1.0) ? videoTrack.nominalFrameRate : 30.0;
    BOOL hasAudio = [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;

    NSString *nowISO = [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate date]];
    NSDictionary *meta = @{
        @"id": sessionID,
        @"kind": @"video",
        @"title": title.length > 0 ? title : (videoURL.lastPathComponent ?: @"Recording"),
        @"createdAt": nowISO,
        @"mediaFile": mediaFile,
        @"mediaMime": MimeTypeForExtension(ext),
        @"width": @(MAX(0, (NSInteger)round(size.width))),
        @"height": @(MAX(0, (NSInteger)round(size.height))),
        @"duration": @(isfinite(duration) && duration > 0 ? duration : 0.0),
        @"fps": @(round(fps)),
        @"hasAudio": @(hasAudio),
        @"saved": @(saved),
        @"pinned": @(pinned),
        @"shareToken": shareToken,
        @"publicURL": [NSNull null],
        @"publicExpiresAt": [NSNull null],
        @"publicProvider": [NSNull null],
        @"chapters": @[],
        @"transcript": @[],
        @"overlays": @[],
        @"initialEdit": SerializeEdit(edit)
    };
    @synchronized(self) {
        if (![self writeMeta:meta forSessionID:sessionID]) {
            if (error) *error = StudioError(13, @"Could not save Studio session metadata.");
            return nil;
        }
        _tokenToSessionID[shareToken] = sessionID;
    }
    if (saved) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            [self ensureThumbnailForSessionID:sessionID meta:meta];
        });
    }
    return sessionID;
}

- (nullable NSURL *)createVideoSessionWithURL:(NSURL *)videoURL
                                        title:(nullable NSString *)title
                                         edit:(nullable CSVideoEdit *)edit
                                        error:(NSError * _Nullable * _Nullable)error {
    if (![self ensureStartedWithError:error]) {
        return nil;
    }
    NSString *sessionID = [self createVideoSessionRecordWithURL:videoURL title:title edit:edit saved:NO pinned:NO error:error];
    if (sessionID == nil) {
        return nil;
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/studio/%@", self.port, sessionID]];
}

- (nullable NSString *)saveVideoToLibrary:(NSURL *)videoURL
                                    title:(nullable NSString *)title
                                     edit:(nullable CSVideoEdit *)edit
                                   pinned:(BOOL)pinned
                                    error:(NSError * _Nullable * _Nullable)error {
    return [self createVideoSessionRecordWithURL:videoURL title:title edit:edit saved:YES pinned:pinned error:error];
}

#pragma mark - Static Asset Lookup

- (nullable NSURL *)assetURLForFilename:(NSString *)filename {
    if (filename.length == 0 || [filename containsString:@".."] || [filename containsString:@"/"] || [filename containsString:@"\\"]) {
        return nil;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *bundleDir = [[NSBundle mainBundle].resourceURL URLByAppendingPathComponent:@"Studio" isDirectory:YES];
    NSURL *candidate = [bundleDir URLByAppendingPathComponent:filename];
    if (bundleDir != nil && [fm fileExistsAtPath:candidate.path]) {
        return candidate;
    }
    NSURL *cwdDir = [[NSURL fileURLWithPath:fm.currentDirectoryPath] URLByAppendingPathComponent:@"Choxieshoot/Studio" isDirectory:YES];
    NSURL *fallback = [cwdDir URLByAppendingPathComponent:filename];
    if ([fm fileExistsAtPath:fallback.path]) {
        return fallback;
    }
    return nil;
}

#pragma mark - HTTP Parsing & Routing

- (void)handleClientSocket:(int)fd isLoopback:(BOOL)isLoopback {
    NSMutableData *buffer = [NSMutableData data];
    uint8_t chunk[8192];
    NSRange headerEnd = NSMakeRange(NSNotFound, 0);
    NSData *delim = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];

    while (headerEnd.location == NSNotFound) {
        ssize_t n = recv(fd, chunk, sizeof(chunk), 0);
        if (n <= 0) return;
        [buffer appendBytes:chunk length:(size_t)n];
        headerEnd = [buffer rangeOfData:delim options:0 range:NSMakeRange(0, buffer.length)];
        if (buffer.length > kMaxHeaderBytes && headerEnd.location == NSNotFound) {
            SendJSONError(fd, 400, @"Header too large.");
            return;
        }
    }

    NSData *headerData = [buffer subdataWithRange:NSMakeRange(0, headerEnd.location)];
    NSString *headerString = [[NSString alloc] initWithData:headerData encoding:NSUTF8StringEncoding];
    if (headerString == nil) {
        headerString = [[NSString alloc] initWithData:headerData encoding:NSISOLatin1StringEncoding];
    }
    NSArray<NSString *> *lines = [headerString componentsSeparatedByString:@"\r\n"];
    if (lines.count == 0) {
        SendJSONError(fd, 400, @"Empty request.");
        return;
    }
    NSArray<NSString *> *reqParts = [lines[0] componentsSeparatedByString:@" "];
    if (reqParts.count < 2) {
        SendJSONError(fd, 400, @"Malformed request line.");
        return;
    }
    NSString *method = reqParts[0].uppercaseString;
    NSString *target = reqParts[1];
    BOOL headOnly = [method isEqualToString:@"HEAD"];

    if ([method isEqualToString:@"OPTIONS"]) {
        SendResponse(fd, 204, @"text/plain", nil, YES, @{
            @"Access-Control-Allow-Methods": @"GET, HEAD, POST, PATCH, DELETE, OPTIONS",
            @"Access-Control-Allow-Headers": @"Content-Type, Range"
        });
        return;
    }

    NSMutableDictionary<NSString *, NSString *> *headers = [NSMutableDictionary dictionary];
    for (NSUInteger i = 1; i < lines.count; i++) {
        NSRange colon = [lines[i] rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *key = [lines[i] substringToIndex:colon.location].lowercaseString;
        NSString *val = [[lines[i] substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        headers[key] = val;
    }

    NSUInteger contentLength = (NSUInteger)strtoull(headers[@"content-length"].UTF8String ?: "0", NULL, 10);
    if (contentLength > kMaxRequestBodyBytes) {
        SendJSONError(fd, 413, @"Payload exceeds 150 MB limit.");
        return;
    }

    NSUInteger bodyStart = headerEnd.location + headerEnd.length;
    NSMutableData *body = [NSMutableData dataWithCapacity:MIN(contentLength, 4 * 1024 * 1024)];
    if (buffer.length > bodyStart) {
        [body appendData:[buffer subdataWithRange:NSMakeRange(bodyStart, buffer.length - bodyStart)]];
    }
    if (contentLength > body.length && [[headers[@"expect"] lowercaseString] isEqualToString:@"100-continue"]) {
        NSData *cont = [@"HTTP/1.1 100 Continue\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
        SendAll(fd, cont.bytes, cont.length);
    }
    while (body.length < contentLength) {
        size_t toRead = MIN(sizeof(chunk), contentLength - body.length);
        ssize_t n = recv(fd, chunk, toRead, 0);
        if (n <= 0) break;
        [body appendBytes:chunk length:(size_t)n];
    }
    if (body.length > contentLength) {
        body = [[body subdataWithRange:NSMakeRange(0, contentLength)] mutableCopy];
    }

    NSString *path = target;
    NSString *queryString = nil;
    NSRange q = [target rangeOfString:@"?"];
    if (q.location != NSNotFound) {
        path = [target substringToIndex:q.location];
        queryString = [target substringFromIndex:q.location + 1];
    }
    path = path.stringByRemovingPercentEncoding ?: path;
    NSDictionary<NSString *, NSString *> *query = ParseQueryString(queryString);

    [self routeMethod:method path:path query:query headers:headers body:body fd:fd isLoopback:isLoopback headOnly:headOnly];
}

- (void)routeMethod:(NSString *)method
               path:(NSString *)path
              query:(NSDictionary<NSString *, NSString *> *)query
            headers:(NSDictionary<NSString *, NSString *> *)headers
               body:(NSData *)body
                 fd:(int)fd
         isLoopback:(BOOL)isLoopback
           headOnly:(BOOL)headOnly {

    // Health check
    if ([path isEqualToString:@"/api/health"]) {
        SendJSON(fd, 200, @{@"ok": @YES, @"port": @(self.port)}, headOnly);
        return;
    }

    // Static assets (allowed on loopback + LAN)
    if ([path hasPrefix:@"/assets/"]) {
        NSString *filename = [path substringFromIndex:8];
        NSURL *assetURL = [self assetURLForFilename:filename];
        if (assetURL == nil) {
            SendJSONError(fd, 404, @"Asset not found.");
            return;
        }
        NSData *data = [NSData dataWithContentsOfURL:assetURL];
        SendResponse(fd, 200, MimeTypeForExtension(filename.pathExtension), data, headOnly, nil);
        return;
    }

    // Share watch page (allowed on loopback + LAN)
    if ([path hasPrefix:@"/view/"]) {
        NSString *token = [path substringFromIndex:6];
        if ([self sessionIDForShareToken:token] == nil) {
            SendJSONError(fd, 404, @"Shared link not found or expired.");
            return;
        }
        NSURL *htmlURL = [self assetURLForFilename:@"view.html"];
        if (htmlURL == nil) {
            SendJSONError(fd, 500, @"Studio viewer asset missing.");
            return;
        }
        SendResponse(fd, 200, @"text/html; charset=utf-8", [NSData dataWithContentsOfURL:htmlURL], headOnly, nil);
        return;
    }

    // Read-only shared metadata (allowed on loopback + LAN)
    if ([path hasPrefix:@"/api/shared/"]) {
        NSString *token = [path substringFromIndex:12];
        NSString *sessionID = [self sessionIDForShareToken:token];
        NSDictionary *meta = sessionID ? [self readMetaForSessionID:sessionID] : nil;
        if (meta == nil) {
            SendJSONError(fd, 404, @"Shared link not found.");
            return;
        }
        NSDictionary *payload = @{
            @"title": meta[@"title"] ?: @"Shared Capture",
            @"kind": meta[@"kind"] ?: @"photo",
            @"width": meta[@"width"] ?: @0,
            @"height": meta[@"height"] ?: @0,
            @"duration": meta[@"duration"] ?: @0,
            @"createdAt": meta[@"createdAt"] ?: @"",
            @"chapters": meta[@"chapters"] ?: @[],
            @"transcript": meta[@"transcript"] ?: @[],
            @"mediaURL": [NSString stringWithFormat:@"/api/shared-media/%@", token]
        };
        SendJSON(fd, 200, payload, headOnly);
        return;
    }

    // Read-only shared media streaming (allowed on loopback + LAN)
    if ([path hasPrefix:@"/api/shared-media/"]) {
        NSString *token = [path substringFromIndex:18];
        NSString *sessionID = [self sessionIDForShareToken:token];
        NSDictionary *meta = sessionID ? [self readMetaForSessionID:sessionID] : nil;
        if (meta == nil) {
            SendJSONError(fd, 404, @"Shared media not found.");
            return;
        }
        NSURL *mediaURL = [self bestShareMediaURLForSessionID:sessionID meta:meta outMime:nil outExt:nil];
        if (mediaURL == nil) {
            SendJSONError(fd, 404, @"Media missing.");
            return;
        }
        BOOL download = [query[@"download"] isEqualToString:@"1"];
        NSString *ext = mediaURL.pathExtension ?: @"bin";
        NSString *dlName = [NSString stringWithFormat:@"%@.%@", [meta[@"title"] ?: @"Choxieshoot" stringByReplacingOccurrencesOfString:@"/" withString:@"-"], ext];
        StreamFileWithRange(fd, mediaURL, MimeTypeForExtension(ext), headers[@"range"], headOnly, download, dlName);
        return;
    }

    // Everything below is strictly loopback-only (editing & local file write routes).
    if (!isLoopback) {
        SendJSONError(fd, 403, @"Editing routes are restricted to this Mac.");
        return;
    }

    // Studio Library Home (loopback-only)
    if ([path isEqualToString:@"/"] || [path isEqualToString:@"/library"] || [path isEqualToString:@"/library/"]) {
        NSURL *htmlURL = [self assetURLForFilename:@"library.html"];
        if (htmlURL == nil) {
            SendJSONError(fd, 500, @"Studio library.html asset missing.");
            return;
        }
        SendResponse(fd, 200, @"text/html; charset=utf-8", [NSData dataWithContentsOfURL:htmlURL], headOnly, nil);
        return;
    }

    // List all Studio sessions
    if ([path isEqualToString:@"/api/sessions"] && ([method isEqualToString:@"GET"] || headOnly)) {
        NSArray<NSDictionary *> *sessions = [self allSessionsSorted];
        unsigned long long totalBytes = 0;
        for (NSDictionary *s in sessions) {
            totalBytes += [s[@"fileSize"] unsignedLongLongValue];
        }
        SendJSON(fd, 200, @{
            @"sessions": sessions,
            @"count": @(sessions.count),
            @"totalBytes": @(totalBytes),
            @"retentionDays": @([CSPrefs integerForKey:CSLibraryRetentionDaysKey])
        }, headOnly);
        return;
    }

    // Batch delete selected sessions
    if ([path isEqualToString:@"/api/sessions/batch-delete"] && [method isEqualToString:@"POST"]) {
        NSDictionary *dict = body.length > 0 ? [NSJSONSerialization JSONObjectWithData:body options:0 error:nil] : nil;
        NSArray *ids = [dict isKindOfClass:[NSDictionary class]] && [dict[@"ids"] isKindOfClass:[NSArray class]] ? dict[@"ids"] : @[];
        NSUInteger deleted = 0;
        for (id item in ids) {
            if ([item isKindOfClass:[NSString class]] && [self deleteSessionDirectoryForID:item]) {
                deleted++;
            }
        }
        unsigned long long remainingBytes = 0;
        [self librarySessionCountAndTotalBytes:&remainingBytes];
        SendJSON(fd, 200, @{@"ok": @YES, @"deleted": @(deleted), @"remainingBytes": @(remainingBytes)}, NO);
        return;
    }

    // Cleanup unpinned or expired Library sessions
    if ([path isEqualToString:@"/api/sessions/cleanup"] && [method isEqualToString:@"POST"]) {
        NSDictionary *dict = body.length > 0 ? [NSJSONSerialization JSONObjectWithData:body options:0 error:nil] : nil;
        NSString *mode = [dict isKindOfClass:[NSDictionary class]] && [dict[@"mode"] isKindOfClass:[NSString class]]
            ? [dict[@"mode"] lowercaseString]
            : @"expired";
        NSUInteger deleted = [mode isEqualToString:@"unpinned"]
            ? [self cleanUnpinnedLibrarySessions]
            : [self cleanExpiredLibrarySessions];
        unsigned long long remainingBytes = 0;
        [self librarySessionCountAndTotalBytes:&remainingBytes];
        SendJSON(fd, 200, @{@"ok": @YES, @"deleted": @(deleted), @"remainingBytes": @(remainingBytes)}, NO);
        return;
    }

    // Import a new photo/video file directly from Library drag-and-drop / picker
    if ([path isEqualToString:@"/api/sessions/import"] && [method isEqualToString:@"POST"]) {
        [self handleImportMedia:body query:query fd:fd];
        return;
    }

    // Thumbnail streaming for Library cards
    if ([path hasPrefix:@"/api/thumb/"]) {
        NSString *sessionID = [path substringFromIndex:11];
        NSDictionary *meta = [self readMetaForSessionID:sessionID];
        if (meta == nil) {
            SendJSONError(fd, 404, @"Session not found.");
            return;
        }
        NSURL *thumbURL = [self ensureThumbnailForSessionID:sessionID meta:meta];
        if (thumbURL == nil) {
            SendJSONError(fd, 404, @"Thumbnail unavailable.");
            return;
        }
        NSData *thumbData = [NSData dataWithContentsOfURL:thumbURL];
        SendResponse(fd, 200, MimeTypeForExtension(thumbURL.pathExtension), thumbData, headOnly, @{
            @"Cache-Control": @"private, max-age=300"
        });
        return;
    }

    // Studio editor page
    if ([path hasPrefix:@"/studio/"]) {
        NSString *sessionID = [path substringFromIndex:8];
        if ([self readMetaForSessionID:sessionID] == nil) {
            SendJSONError(fd, 404, @"Studio session not found.");
            return;
        }
        NSURL *htmlURL = [self assetURLForFilename:@"index.html"];
        if (htmlURL == nil) {
            SendJSONError(fd, 500, @"Studio index.html asset missing.");
            return;
        }
        SendResponse(fd, 200, @"text/html; charset=utf-8", [NSData dataWithContentsOfURL:htmlURL], headOnly, nil);
        return;
    }

    // Original media streaming for editor
    if ([path hasPrefix:@"/api/media/"]) {
        NSString *sessionID = [path substringFromIndex:11];
        NSDictionary *meta = [self readMetaForSessionID:sessionID];
        if (meta == nil) {
            SendJSONError(fd, 404, @"Session not found.");
            return;
        }
        NSURL *mediaURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:meta[@"mediaFile"] ?: @""];
        NSString *mime = meta[@"mediaMime"] ?: MimeTypeForExtension(mediaURL.pathExtension);
        StreamFileWithRange(fd, mediaURL, mime, headers[@"range"], headOnly, NO, nil);
        return;
    }

    // Session API routes
    if ([path hasPrefix:@"/api/sessions/"]) {
        NSString *rest = [path substringFromIndex:14];
        NSArray<NSString *> *parts = [rest componentsSeparatedByString:@"/"];
        NSString *sessionID = parts.firstObject;
        NSString *action = parts.count > 1 ? parts[1] : @"";

        NSMutableDictionary *meta = [self readMetaForSessionID:sessionID];
        if (meta == nil) {
            SendJSONError(fd, 404, @"Session not found.");
            return;
        }

        if (action.length == 0) {
            if ([method isEqualToString:@"GET"] || headOnly) {
                SendJSON(fd, 200, [self enrichedSessionJSON:meta], headOnly);
                return;
            }
            if ([method isEqualToString:@"DELETE"]) {
                [self deleteSessionDirectoryForID:sessionID];
                SendJSON(fd, 200, @{@"ok": @YES}, NO);
                return;
            }
            if ([method isEqualToString:@"PATCH"]) {
                NSDictionary *patch = [NSJSONSerialization JSONObjectWithData:body options:0 error:nil];
                if (![patch isKindOfClass:[NSDictionary class]]) {
                    SendJSONError(fd, 400, @"Invalid JSON body.");
                    return;
                }
                @synchronized(self) {
                    meta = [self readMetaForSessionID:sessionID];
                    for (NSString *key in @[@"title", @"chapters", @"transcript", @"overlays", @"studioState"]) {
                        if (patch[key] != nil) {
                            meta[key] = patch[key];
                        }
                    }
                    for (NSString *boolKey in @[@"pinned", @"saved"]) {
                        if (patch[boolKey] != nil && [patch[boolKey] respondsToSelector:@selector(boolValue)]) {
                            meta[boolKey] = @([patch[boolKey] boolValue]);
                        }
                    }
                    [self writeMeta:meta forSessionID:sessionID];
                }
                SendJSON(fd, 200, [self enrichedSessionJSON:meta], NO);
                return;
            }
            SendJSONError(fd, 405, @"Method not allowed.");
            return;
        }

        if ([action isEqualToString:@"copy"] && [method isEqualToString:@"POST"]) {
            NSURL *mediaURL = [self bestShareMediaURLForSessionID:sessionID meta:meta outMime:nil outExt:nil];
            if (mediaURL == nil) {
                SendJSONError(fd, 404, @"Media file not found.");
                return;
            }
            BOOL isVideo = [[meta[@"kind"] lowercaseString] isEqualToString:@"video"];
            __block BOOL ok = NO;
            dispatch_sync(dispatch_get_main_queue(), ^{
                if (isVideo) {
                    NSPasteboard *pb = [NSPasteboard generalPasteboard];
                    [pb clearContents];
                    ok = [pb writeObjects:@[mediaURL]];
                } else {
                    NSImage *img = [[NSImage alloc] initWithContentsOfURL:mediaURL];
                    if (img != nil) {
                        ok = [CSImageOutput copyImage:img];
                    }
                }
            });
            if (ok) {
                SendJSON(fd, 200, @{@"ok": @YES}, NO);
            } else {
                SendJSONError(fd, 500, @"Could not copy item to clipboard.");
            }
            return;
        }

        if ([action isEqualToString:@"duplicate"] && [method isEqualToString:@"POST"]) {
            [self handleDuplicateSessionID:sessionID meta:meta fd:fd];
            return;
        }

        if ([action isEqualToString:@"save"] && [method isEqualToString:@"POST"]) {
            [self handleSaveForSessionID:sessionID meta:meta query:query body:body fd:fd];
            return;
        }
        if ([action isEqualToString:@"export-native"] && [method isEqualToString:@"POST"]) {
            [self handleNativeExportForSessionID:sessionID meta:meta body:body fd:fd];
            return;
        }
        if ([action isEqualToString:@"transcribe"] && [method isEqualToString:@"POST"]) {
            [self handleTranscribeForSessionID:sessionID meta:meta fd:fd];
            return;
        }
        if ([action isEqualToString:@"share-public"] && [method isEqualToString:@"POST"]) {
            [self handleSharePublicForSessionID:sessionID meta:meta query:query body:body fd:fd];
            return;
        }
        if ([action isEqualToString:@"create-photo"] && [method isEqualToString:@"POST"]) {
            [self handleCreatePhotoFromFrame:body query:query fd:fd];
            return;
        }
    }

    SendJSONError(fd, 404, @"Route not found.");
}

#pragma mark - Route Handlers

- (NSURL * _Nullable)bestShareMediaURLForSessionID:(NSString *)sessionID
                                              meta:(NSDictionary *)meta
                                           outMime:(NSString * _Nullable * _Nullable)outMime
                                            outExt:(NSString * _Nullable * _Nullable)outExt {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *dir = [self sessionDirForID:sessionID];
    NSString *latest = meta[@"latestExportFile"];
    if ([latest isKindOfClass:[NSString class]] && latest.length > 0) {
        NSURL *candidate = [dir URLByAppendingPathComponent:latest];
        if ([fm fileExistsAtPath:candidate.path]) {
            if (outExt) *outExt = latest.pathExtension;
            if (outMime) *outMime = MimeTypeForExtension(latest.pathExtension);
            return candidate;
        }
    }
    NSString *orig = meta[@"mediaFile"];
    if ([orig isKindOfClass:[NSString class]] && orig.length > 0) {
        NSURL *candidate = [dir URLByAppendingPathComponent:orig];
        if ([fm fileExistsAtPath:candidate.path]) {
            if (outExt) *outExt = orig.pathExtension;
            if (outMime) *outMime = meta[@"mediaMime"] ?: MimeTypeForExtension(orig.pathExtension);
            return candidate;
        }
    }
    return nil;
}

- (void)handleSaveForSessionID:(NSString *)sessionID
                          meta:(NSMutableDictionary *)meta
                         query:(NSDictionary<NSString *, NSString *> *)query
                          body:(NSData *)body
                            fd:(int)fd {
    if (body.length == 0) {
        SendJSONError(fd, 400, @"Empty export payload.");
        return;
    }
    NSString *fallbackExt = [meta[@"kind"] isEqualToString:@"video"] ? @"webm" : @"png";
    NSString *ext = SafeFileExtension(query[@"ext"], fallbackExt);
    NSURL *destURL = [CSPrefs newFileURLWithExtension:ext];
    [[NSFileManager defaultManager] createDirectoryAtURL:destURL.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    NSError *writeErr = nil;
    if (![body writeToURL:destURL options:NSDataWritingAtomic error:&writeErr]) {
        SendJSONError(fd, 500, writeErr.localizedDescription ?: @"Could not save export.");
        return;
    }
    // Also cache latest export inside the session folder so share links send the rendered result.
    NSString *latestName = [NSString stringWithFormat:@"latest-export.%@", ext];
    NSURL *latestURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:latestName];
    [body writeToURL:latestURL options:NSDataWritingAtomic error:nil];
    @synchronized(self) {
        NSMutableDictionary *fresh = [self readMetaForSessionID:sessionID] ?: meta;
        fresh[@"latestExportFile"] = latestName;
        [self writeMeta:fresh forSessionID:sessionID];
    }
    SendJSON(fd, 200, @{
        @"ok": @YES,
        @"filename": destURL.lastPathComponent ?: @"",
        @"folder": destURL.URLByDeletingLastPathComponent.lastPathComponent ?: @"",
        @"path": destURL.path ?: @"",
        @"bytes": @(body.length)
    }, NO);
}

- (void)handleNativeExportForSessionID:(NSString *)sessionID
                                  meta:(NSMutableDictionary *)meta
                                  body:(NSData *)body
                                    fd:(int)fd {
    if (![meta[@"kind"] isEqualToString:@"video"]) {
        SendJSONError(fd, 400, @"Native video export is only for video sessions.");
        return;
    }
    NSDictionary *dict = body.length > 0 ? [NSJSONSerialization JSONObjectWithData:body options:0 error:nil] : @{};
    CSVideoEdit *edit = [dict isKindOfClass:[NSDictionary class]] ? DeserializeEdit(dict) : [[CSVideoEdit alloc] init];
    NSURL *sourceURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:meta[@"mediaFile"] ?: @"source.mp4"];
    NSURL *destURL = [CSPrefs newFileURLWithExtension:@"mp4"];
    [[NSFileManager defaultManager] createDirectoryAtURL:destURL.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    __block NSError *exportError = nil;
    [VideoEditorEngine exportVideoAtURL:sourceURL edit:edit toDestination:destURL progress:nil completion:^(BOOL success, NSError *error) {
        ok = success;
        exportError = error;
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(180 * NSEC_PER_SEC)));

    if (!ok) {
        SendJSONError(fd, 500, exportError.localizedDescription ?: @"Native export failed.");
        return;
    }
    NSURL *latestURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:@"latest-export.mp4"];
    [[NSFileManager defaultManager] removeItemAtURL:latestURL error:nil];
    if (![[NSFileManager defaultManager] linkItemAtURL:destURL toURL:latestURL error:nil]) {
        [[NSFileManager defaultManager] copyItemAtURL:destURL toURL:latestURL error:nil];
    }
    @synchronized(self) {
        NSMutableDictionary *fresh = [self readMetaForSessionID:sessionID] ?: meta;
        fresh[@"latestExportFile"] = @"latest-export.mp4";
        [self writeMeta:fresh forSessionID:sessionID];
    }
    NSNumber *bytes = nil;
    [destURL getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
    SendJSON(fd, 200, @{
        @"ok": @YES,
        @"filename": destURL.lastPathComponent ?: @"",
        @"folder": destURL.URLByDeletingLastPathComponent.lastPathComponent ?: @"",
        @"bytes": bytes ?: @0
    }, NO);
}

- (void)handleTranscribeForSessionID:(NSString *)sessionID
                                meta:(NSMutableDictionary *)meta
                                  fd:(int)fd {
    if (IsTestMode()) {
        NSArray *mockSegments = @[
            @{@"start": @0.0, @"end": @2.8, @"text": @"Hey everyone, welcome to this quick product walkthrough."},
            @{@"start": @3.2, @"end": @6.4, @"text": @"Here is how the new Studio timeline cuts pauses automatically."},
            @{@"start": @6.9, @"end": @9.6, @"text": @"Click Share to send a clean watch link with chapters."}
        ];
        NSString *fullText = @"Hey everyone, welcome to this quick product walkthrough. Here is how the new Studio timeline cuts pauses automatically. Click Share to send a clean watch link with chapters.";
        @synchronized(self) {
            NSMutableDictionary *fresh = [self readMetaForSessionID:sessionID] ?: meta;
            fresh[@"transcript"] = mockSegments;
            [self writeMeta:fresh forSessionID:sessionID];
        }
        SendJSON(fd, 200, @{@"ok": @YES, @"segments": mockSegments, @"fullText": fullText}, NO);
        return;
    }

    if (![meta[@"kind"] isEqualToString:@"video"]) {
        SendJSONError(fd, 400, @"Transcription is only available for videos.");
        return;
    }
    if ([SFSpeechRecognizer class] == nil) {
        SendJSON(fd, 200, @{@"ok": @NO, @"reason": @"Speech recognition is unavailable on this macOS version."}, NO);
        return;
    }

    __block SFSpeechRecognizerAuthorizationStatus authStatus = [SFSpeechRecognizer authorizationStatus];
    if (authStatus == SFSpeechRecognizerAuthorizationStatusNotDetermined) {
        dispatch_semaphore_t authSem = dispatch_semaphore_create(0);
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
            authStatus = status;
            dispatch_semaphore_signal(authSem);
        }];
        dispatch_semaphore_wait(authSem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)));
    }
    if (authStatus != SFSpeechRecognizerAuthorizationStatusAuthorized) {
        SendJSON(fd, 200, @{
            @"ok": @NO,
            @"needsPermission": @YES,
            @"reason": @"Allow Speech Recognition for Choxieshoot in System Settings → Privacy & Security."
        }, NO);
        return;
    }

    SFSpeechRecognizer *recognizer = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale currentLocale]];
    if (recognizer == nil || !recognizer.isAvailable) {
        SendJSON(fd, 200, @{@"ok": @NO, @"reason": @"Speech recognizer is currently unavailable."}, NO);
        return;
    }

    NSURL *mediaURL = [[self sessionDirForID:sessionID] URLByAppendingPathComponent:meta[@"mediaFile"] ?: @"source.mp4"];
    SFSpeechURLRecognitionRequest *request = [[SFSpeechURLRecognitionRequest alloc] initWithURL:mediaURL];
    if (@available(macOS 13.0, *)) {
        request.addsPunctuation = YES;
    }
    request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition;

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block BOOL finished = NO;
    __block NSString *errorMsg = nil;
    __block NSArray *segments = @[];
    __block NSString *fullText = @"";

    SFSpeechRecognitionTask *task = [recognizer recognitionTaskWithRequest:request resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        if (finished) return;
        if (error != nil) {
            errorMsg = error.localizedDescription;
            finished = YES;
            dispatch_semaphore_signal(sem);
            return;
        }
        if (result != nil && result.isFinal) {
            fullText = result.bestTranscription.formattedString ?: @"";
            NSMutableArray *built = [NSMutableArray array];
            NSMutableArray<NSString *> *words = [NSMutableArray array];
            double segStart = -1.0;
            double segEnd = 0.0;
            double prevEnd = 0.0;

            for (SFTranscriptionSegment *seg in result.bestTranscription.segments) {
                double s = seg.timestamp;
                double e = seg.timestamp + MAX(0.05, seg.duration);
                BOOL gapBreak = (words.count > 0 && (s - prevEnd) > 0.75);
                BOOL lengthBreak = (words.count >= 12 || (segStart >= 0 && (e - segStart) > 4.5));
                if (gapBreak || lengthBreak) {
                    [built addObject:@{
                        @"start": @(round(segStart * 100.0) / 100.0),
                        @"end": @(round(segEnd * 100.0) / 100.0),
                        @"text": [words componentsJoinedByString:@" "]
                    }];
                    [words removeAllObjects];
                    segStart = -1.0;
                }
                if (segStart < 0) segStart = s;
                segEnd = e;
                prevEnd = e;
                [words addObject:seg.substring ?: @""];
                if ([seg.substring hasSuffix:@"."] || [seg.substring hasSuffix:@"?"] || [seg.substring hasSuffix:@"!"]) {
                    if (words.count >= 4) {
                        [built addObject:@{
                            @"start": @(round(segStart * 100.0) / 100.0),
                            @"end": @(round(segEnd * 100.0) / 100.0),
                            @"text": [words componentsJoinedByString:@" "]
                        }];
                        [words removeAllObjects];
                        segStart = -1.0;
                    }
                }
            }
            if (words.count > 0 && segStart >= 0) {
                [built addObject:@{
                    @"start": @(round(segStart * 100.0) / 100.0),
                    @"end": @(round(segEnd * 100.0) / 100.0),
                    @"text": [words componentsJoinedByString:@" "]
                }];
            }
            segments = built;
            finished = YES;
            dispatch_semaphore_signal(sem);
        }
    }];

    long timedOut = dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(90 * NSEC_PER_SEC)));
    if (timedOut != 0) {
        [task cancel];
        SendJSON(fd, 200, @{@"ok": @NO, @"reason": @"Transcription timed out."}, NO);
        return;
    }
    if (errorMsg != nil) {
        SendJSON(fd, 200, @{@"ok": @NO, @"reason": errorMsg}, NO);
        return;
    }
    @synchronized(self) {
        NSMutableDictionary *fresh = [self readMetaForSessionID:sessionID] ?: meta;
        fresh[@"transcript"] = segments;
        [self writeMeta:fresh forSessionID:sessionID];
    }
    SendJSON(fd, 200, @{@"ok": @YES, @"segments": segments, @"fullText": fullText}, NO);
}

- (void)handleSharePublicForSessionID:(NSString *)sessionID
                                 meta:(NSMutableDictionary *)meta
                                query:(NSDictionary<NSString *, NSString *> *)query
                                 body:(NSData *)body
                                   fd:(int)fd {
    NSString *expiry = query[@"expiry"];
    NSSet *allowedExpiry = [NSSet setWithArray:@[@"1h", @"12h", @"24h", @"72h"]];
    if (![allowedExpiry containsObject:expiry]) expiry = @"24h";

    if (IsTestMode()) {
        NSString *mockDirectURL = [meta[@"kind"] isEqualToString:@"video"]
            ? @"https://litter.catbox.moe/mock-test.mp4"
            : @"https://litter.catbox.moe/mock-test.png";
        NSString *expiresISO = [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate dateWithTimeIntervalSinceNow:24 * 3600]];
        NSString *watchURL = BuildPublicWatchURL(mockDirectURL, meta, expiresISO, @"litterbox");
        @synchronized(self) {
            NSMutableDictionary *fresh = [self readMetaForSessionID:sessionID] ?: meta;
            fresh[@"publicURL"] = watchURL;
            fresh[@"publicDirectURL"] = mockDirectURL;
            fresh[@"publicExpiresAt"] = expiresISO;
            fresh[@"publicProvider"] = @"litterbox";
            [self writeMeta:fresh forSessionID:sessionID];
        }
        SendJSON(fd, 200, @{
            @"ok": @YES,
            @"url": watchURL,
            @"directURL": mockDirectURL,
            @"provider": @"litterbox",
            @"expiresIn": expiry,
            @"expiresAt": expiresISO
        }, NO);
        return;
    }

    NSString *ext = nil;
    NSString *mime = nil;
    NSData *uploadData = nil;
    if (body.length > 0) {
        ext = SafeFileExtension(query[@"ext"], [meta[@"kind"] isEqualToString:@"video"] ? @"mp4" : @"png");
        mime = MimeTypeForExtension(ext);
        uploadData = body;
        // Cache latest uploaded render too.
        NSString *latestName = [NSString stringWithFormat:@"latest-export.%@", ext];
        [body writeToURL:[[self sessionDirForID:sessionID] URLByAppendingPathComponent:latestName] options:NSDataWritingAtomic error:nil];
    } else {
        NSURL *mediaURL = [self bestShareMediaURLForSessionID:sessionID meta:meta outMime:&mime outExt:&ext];
        if (mediaURL == nil) {
            SendJSONError(fd, 404, @"No media available to upload.");
            return;
        }
        // Mix multi-track recordings (e.g. mic + system audio) into one web-compatible MP4 track
        // and guarantee fast-start moov placement for instant online streaming.
        if ([meta[@"kind"] isEqualToString:@"video"]) {
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:mediaURL options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
            if ([asset tracksWithMediaType:AVMediaTypeAudio].count >= 2) {
                NSURL *mixedURL = [[NSURL fileURLWithPath:NSTemporaryDirectory()]
                                   URLByAppendingPathComponent:[NSString stringWithFormat:@"choxieshoot-mix-%@.mp4", [NSUUID.UUID.UUIDString substringToIndex:8]]];
                dispatch_semaphore_t sem = dispatch_semaphore_create(0);
                __block BOOL mixOK = NO;
                [VideoEditorEngine exportVideoAtURL:mediaURL
                                               edit:[[CSVideoEdit alloc] init]
                                      toDestination:mixedURL
                                           progress:nil
                                         completion:^(BOOL success, NSError *err) {
                    mixOK = success;
                    dispatch_semaphore_signal(sem);
                }];
                dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(180 * NSEC_PER_SEC)));
                if (mixOK) {
                    uploadData = [NSData dataWithContentsOfURL:mixedURL];
                    ext = @"mp4";
                    mime = @"video/mp4";
                }
                [[NSFileManager defaultManager] removeItemAtURL:mixedURL error:nil];
            }
        }
        if (uploadData.length == 0) {
            uploadData = [NSData dataWithContentsOfURL:mediaURL];
        }
    }
    if (uploadData.length == 0) {
        SendJSONError(fd, 400, @"Upload file is empty.");
        return;
    }
    NSString *fileName = [NSString stringWithFormat:@"choxieshoot-%@.%@", sessionID, ext ?: @"png"];

    // 1. Primary: litterbox.catbox.moe
    NSString *uploadedURL = [self uploadToLitterbox:uploadData fileName:fileName mimeType:mime ?: @"application/octet-stream" expiry:expiry];
    NSString *provider = @"litterbox";

    // 2. Fallback: tmpfiles.org (rewritten to /dl/ for direct inline streaming)
    if (uploadedURL.length == 0) {
        uploadedURL = [self uploadToTmpfiles:uploadData fileName:fileName mimeType:mime ?: @"application/octet-stream"];
        provider = @"tmpfiles";
    }
    if (uploadedURL.length == 0) {
        SendJSONError(fd, 502, @"Could not reach public link host. Try the local Wi-Fi link instead.");
        return;
    }
    double hours = [expiry isEqualToString:@"1h"] ? 1 : ([expiry isEqualToString:@"12h"] ? 12 : ([expiry isEqualToString:@"72h"] ? 72 : 24));
    NSString *expiresISO = [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate dateWithTimeIntervalSinceNow:hours * 3600]];
    NSString *watchURL = nil;
    @synchronized(self) {
        NSMutableDictionary *fresh = [self readMetaForSessionID:sessionID] ?: meta;
        watchURL = BuildPublicWatchURL(uploadedURL, fresh, expiresISO, provider);
        fresh[@"publicURL"] = watchURL;
        fresh[@"publicDirectURL"] = uploadedURL;
        fresh[@"publicExpiresAt"] = expiresISO;
        fresh[@"publicProvider"] = provider;
        [self writeMeta:fresh forSessionID:sessionID];
    }
    SendJSON(fd, 200, @{
        @"ok": @YES,
        @"url": watchURL,
        @"directURL": uploadedURL,
        @"provider": provider,
        @"expiresIn": expiry,
        @"expiresAt": expiresISO
    }, NO);
}

- (nullable NSString *)uploadToLitterbox:(NSData *)data fileName:(NSString *)fileName mimeType:(NSString *)mimeType expiry:(NSString *)expiry {
    NSString *boundary = [NSString stringWithFormat:@"Choxie%@", RandomToken(16)];
    NSData *body = BuildMultipartBody(boundary, @{@"reqtype": @"fileupload", @"time": expiry}, @"fileToUpload", fileName, mimeType, data);
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://litterbox.catbox.moe/resources/internals/api.php"]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 60.0;
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSString *resultURL = nil;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *resp, NSURLResponse *urlResp, NSError *err) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)urlResp;
        if (err == nil && http.statusCode >= 200 && http.statusCode < 300 && resp.length > 0) {
            NSString *text = [[[NSString alloc] initWithData:resp encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([text hasPrefix:@"https://"]) {
                resultURL = text;
            }
        }
        dispatch_semaphore_signal(sem);
    }] resume];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(65 * NSEC_PER_SEC)));
    return resultURL;
}

- (nullable NSString *)uploadToTmpfiles:(NSData *)data fileName:(NSString *)fileName mimeType:(NSString *)mimeType {
    NSString *boundary = [NSString stringWithFormat:@"Choxie%@", RandomToken(16)];
    NSData *body = BuildMultipartBody(boundary, @{}, @"file", fileName, mimeType, data);
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://tmpfiles.org/api/v1/upload"]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 60.0;
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSString *resultURL = nil;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *resp, NSURLResponse *urlResp, NSError *err) {
        if (err == nil && resp.length > 0) {
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:resp options:0 error:nil];
            NSString *url = [json[@"data"] isKindOfClass:[NSDictionary class]] ? json[@"data"][@"url"] : nil;
            if ([url isKindOfClass:[NSString class]] && [url hasPrefix:@"http"]) {
                resultURL = RewriteTmpfilesToDirectURL(url);
            }
        }
        dispatch_semaphore_signal(sem);
    }] resume];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(65 * NSEC_PER_SEC)));
    return resultURL;
}

- (void)handleDuplicateSessionID:(NSString *)sourceID meta:(NSDictionary *)sourceMeta fd:(int)fd {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *newID = [[NSUUID UUID].UUIDString substringToIndex:12].lowercaseString;
    NSString *newToken = RandomToken(16);
    NSURL *srcDir = [self sessionDirForID:sourceID];
    NSURL *dstDir = [self sessionDirForID:newID];
    NSError *err = nil;
    if (![fm createDirectoryAtURL:dstDir withIntermediateDirectories:YES attributes:nil error:&err]) {
        SendJSONError(fd, 500, err.localizedDescription ?: @"Could not duplicate session.");
        return;
    }
    NSString *mediaFile = sourceMeta[@"mediaFile"] ?: @"source.png";
    NSURL *srcMedia = [srcDir URLByAppendingPathComponent:mediaFile];
    NSURL *dstMedia = [dstDir URLByAppendingPathComponent:mediaFile];
    if (![fm linkItemAtURL:srcMedia toURL:dstMedia error:nil]) {
        if (![fm copyItemAtURL:srcMedia toURL:dstMedia error:&err]) {
            [fm removeItemAtURL:dstDir error:nil];
            SendJSONError(fd, 500, err.localizedDescription ?: @"Could not copy media.");
            return;
        }
    }
    NSURL *srcThumb = [srcDir URLByAppendingPathComponent:@"thumb.jpg"];
    if ([fm fileExistsAtPath:srcThumb.path]) {
        [fm copyItemAtURL:srcThumb toURL:[dstDir URLByAppendingPathComponent:@"thumb.jpg"] error:nil];
    }
    NSMutableDictionary *newMeta = [sourceMeta mutableCopy];
    newMeta[@"id"] = newID;
    newMeta[@"shareToken"] = newToken;
    NSString *origTitle = [sourceMeta[@"title"] isKindOfClass:[NSString class]] ? sourceMeta[@"title"] : @"Untitled";
    newMeta[@"title"] = [NSString stringWithFormat:@"%@ (Copy)", origTitle];
    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    newMeta[@"createdAt"] = [iso stringFromDate:[NSDate date]];
    [newMeta removeObjectForKey:@"latestExportFile"];
    @synchronized(self) {
        if (![self writeMeta:newMeta forSessionID:newID]) {
            [fm removeItemAtURL:dstDir error:nil];
            SendJSONError(fd, 500, @"Could not write duplicated metadata.");
            return;
        }
        _tokenToSessionID[newToken] = newID;
    }
    SendJSON(fd, 200, [self enrichedSessionJSON:newMeta], NO);
}

- (void)handleImportMedia:(NSData *)body query:(NSDictionary<NSString *, NSString *> *)query fd:(int)fd {
    if (body.length == 0) {
        SendJSONError(fd, 400, @"No file data received.");
        return;
    }
    NSString *kind = [query[@"kind"] lowercaseString] ?: @"photo";
    BOOL isVideo = [kind isEqualToString:@"video"];
    NSString *ext = [query[@"ext"] lowercaseString];
    if (ext.length == 0 || ext.length > 5 || [ext rangeOfCharacterFromSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]].location != NSNotFound) {
        ext = isVideo ? @"mp4" : @"png";
    }
    NSString *title = query[@"title"].length > 0 ? query[@"title"] : (isVideo ? @"Imported Video" : @"Imported Photo");
    NSString *sessionID = [[NSUUID UUID].UUIDString substringToIndex:12].lowercaseString;
    NSString *shareToken = RandomToken(16);
    NSURL *dir = [self sessionDirForID:sessionID];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;
    if (![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&err]) {
        SendJSONError(fd, 500, err.localizedDescription ?: @"Could not create session folder.");
        return;
    }
    NSString *mediaFile = [NSString stringWithFormat:@"source.%@", ext];
    NSURL *destURL = [dir URLByAppendingPathComponent:mediaFile];
    if (![body writeToURL:destURL options:NSDataWritingAtomic error:&err]) {
        [fm removeItemAtURL:dir error:nil];
        SendJSONError(fd, 500, err.localizedDescription ?: @"Could not save imported file.");
        return;
    }

    NSUInteger w = 0, h = 0;
    double dur = 0.0;
    if (isVideo) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:destURL options:nil];
        CGSize sz = [VideoEditorEngine displaySizeOfAsset:asset];
        w = (NSUInteger)MAX(0, round(sz.width));
        h = (NSUInteger)MAX(0, round(sz.height));
        double d = CMTimeGetSeconds(asset.duration);
        dur = isfinite(d) && d > 0 ? d : 0.0;
    } else {
        NSImage *img = [[NSImage alloc] initWithData:body];
        if (img == nil) {
            [fm removeItemAtURL:dir error:nil];
            SendJSONError(fd, 400, @"Could not decode image file.");
            return;
        }
        CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
        w = cg ? CGImageGetWidth(cg) : (NSUInteger)round(img.size.width);
        h = cg ? CGImageGetHeight(cg) : (NSUInteger)round(img.size.height);
    }

    NSISO8601DateFormatter *iso = [[NSISO8601DateFormatter alloc] init];
    NSDictionary *meta = @{
        @"id": sessionID,
        @"kind": isVideo ? @"video" : @"photo",
        @"title": title,
        @"shareToken": shareToken,
        @"mediaFile": mediaFile,
        @"mediaMime": MimeTypeForExtension(ext),
        @"width": @(w),
        @"height": @(h),
        @"duration": @(dur),
        @"createdAt": [iso stringFromDate:[NSDate date]],
        @"chapters": @[],
        @"transcript": @[],
        @"overlays": @[],
        @"initialEdit": [NSNull null]
    };
    @synchronized(self) {
        if (![self writeMeta:meta forSessionID:sessionID]) {
            [fm removeItemAtURL:dir error:nil];
            SendJSONError(fd, 500, @"Could not save metadata.");
            return;
        }
        _tokenToSessionID[shareToken] = sessionID;
    }
    [self ensureThumbnailForSessionID:sessionID meta:meta];
    SendJSON(fd, 200, [self enrichedSessionJSON:meta], NO);
}

- (void)handleCreatePhotoFromFrame:(NSData *)body query:(NSDictionary<NSString *, NSString *> *)query fd:(int)fd {
    NSImage *image = [[NSImage alloc] initWithData:body];
    if (image == nil) {
        SendJSONError(fd, 400, @"Could not decode frame image.");
        return;
    }
    NSError *err = nil;
    NSString *title = query[@"title"].length > 0 ? query[@"title"] : @"Video Frame";
    NSURL *studioURL = [self createPhotoSessionWithImage:image title:title error:&err];
    if (studioURL == nil) {
        SendJSONError(fd, 500, err.localizedDescription ?: @"Could not create photo session.");
        return;
    }
    SendJSON(fd, 200, @{
        @"ok": @YES,
        @"id": studioURL.lastPathComponent ?: @"",
        @"studioURL": studioURL.absoluteString ?: @""
    }, NO);
}

@end
