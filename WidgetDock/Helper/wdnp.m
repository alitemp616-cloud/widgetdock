// Now Playing helper. Loaded into /usr/bin/perl (an Apple-signed process), because since macOS 15.4 only Apple-signed
// processes may read the system's Now Playing info through the private MediaRemote framework.
// It prints one JSON line per second to stdout and reads commands from stdin:
//   play | pause | toggle | next | prev | skip <seconds, may be negative>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <unistd.h>

typedef void (^InfoCB)(CFDictionaryRef);
typedef void (^BoolCB)(Boolean);
typedef void (^ClientCB)(CFTypeRef);
static void (*getInfo)(dispatch_queue_t, InfoCB);
static void (*getPlaying)(dispatch_queue_t, BoolCB);
static void (*getClient)(dispatch_queue_t, ClientCB);
static CFStringRef (*clientBundle)(CFTypeRef);
static Boolean (*sendCommand)(int, CFDictionaryRef);
static void (*setElapsed)(double);

#define WAIT(sem) (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC)) == 0)

static NSDictionary *fetchInfo(void) {
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    __block NSDictionary *out = nil;
    getInfo(dispatch_get_global_queue(0, 0), ^(CFDictionaryRef d) { if (d) out = [(__bridge NSDictionary *)d copy]; dispatch_semaphore_signal(s); });
    return WAIT(s) ? out : nil;
}

static double currentElapsed(NSDictionary *info, BOOL playing) {
    double e = [info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] doubleValue];
    NSDate *ts = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    NSNumber *rate = info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
    double r = rate ? rate.doubleValue : (playing ? 1 : 0);
    if (ts && r != 0) e += [[NSDate date] timeIntervalSinceDate:ts] * r;
    return e;
}

static void emit(NSDictionary *o) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:o options:0 error:nil];
    if (!d) return;
    fwrite(d.bytes, 1, d.length, stdout); fputc('\n', stdout); fflush(stdout);
}

static NSString *lastArtKey = @"";

static void tick(void) {
    NSDictionary *info = fetchInfo();
    NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"] ?: @"";
    if (!title.length && ![info[@"kMRMediaRemoteNowPlayingInfoDuration"] doubleValue]) { lastArtKey = @""; emit(@{@"none": @YES}); return; }
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    __block BOOL playing = NO;
    getPlaying(dispatch_get_global_queue(0, 0), ^(Boolean p) { playing = p; dispatch_semaphore_signal(s); });
    WAIT(s);
    __block NSString *bundle = @"";
    if (getClient && clientBundle) {
        dispatch_semaphore_t c = dispatch_semaphore_create(0);
        getClient(dispatch_get_global_queue(0, 0), ^(CFTypeRef cl) { if (cl) { CFStringRef b = clientBundle(cl); if (b) bundle = [(__bridge NSString *)b copy]; } dispatch_semaphore_signal(c); });
        WAIT(c);
    }
    NSMutableDictionary *o = [NSMutableDictionary dictionary];
    o[@"title"] = title;
    o[@"artist"] = info[@"kMRMediaRemoteNowPlayingInfoArtist"] ?: @"";
    o[@"album"] = info[@"kMRMediaRemoteNowPlayingInfoAlbum"] ?: @"";
    o[@"bundle"] = bundle;
    o[@"playing"] = @(playing);
    o[@"duration"] = info[@"kMRMediaRemoteNowPlayingInfoDuration"] ?: @0;
    o[@"elapsed"] = @(currentElapsed(info, playing));
    NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
    NSString *key = info[@"kMRMediaRemoteNowPlayingInfoArtworkIdentifier"] ?: [NSString stringWithFormat:@"%@|%lu", title, (unsigned long)art.length];
    o[@"artKey"] = key;
    if (![key isEqualToString:lastArtKey]) { o[@"art"] = art ? [art base64EncodedStringWithOptions:0] : @""; lastArtKey = key; }
    emit(o);
}

static void handle(NSString *line) {
    NSArray *p = [line componentsSeparatedByString:@" "];
    NSString *cmd = p[0];
    if ([cmd isEqualToString:@"dump"]) { NSDictionary *i = fetchInfo(); fprintf(stdout, "DUMP %s\n", i.description.UTF8String); fflush(stdout); }
    else if ([cmd isEqualToString:@"play"]) sendCommand(0, NULL);
    else if ([cmd isEqualToString:@"pause"]) sendCommand(1, NULL);
    else if ([cmd isEqualToString:@"toggle"]) sendCommand(2, NULL);
    else if ([cmd isEqualToString:@"next"]) sendCommand(4, NULL);
    else if ([cmd isEqualToString:@"prev"]) sendCommand(5, NULL);
    else if ([cmd isEqualToString:@"seek"] && p.count > 1 && setElapsed) setElapsed([p[1] doubleValue]);
    else if ([cmd isEqualToString:@"cmd"] && p.count > 2) sendCommand([p[1] intValue], (__bridge CFDictionaryRef)@{@"kMRMediaRemoteOptionSkipInterval": @([p[2] doubleValue])});
    else if ([cmd isEqualToString:@"skip"] && p.count > 1 && setElapsed) {
        NSDictionary *info = fetchInfo();
        if (!info) return;
        double dur = [info[@"kMRMediaRemoteNowPlayingInfoDuration"] doubleValue];
        double to = currentElapsed(info, [info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] doubleValue] != 0) + [p[1] doubleValue];
        setElapsed(MAX(0, dur > 0 ? MIN(dur, to) : to));
    }
}

// Entry point called from perl as an XS function (arguments ignored).
void wd_np_run(void *interp, void *cv) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!h) { emit(@{@"error": @"MediaRemote not found"}); return; }
    getInfo = dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
    getPlaying = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    getClient = dlsym(h, "MRMediaRemoteGetNowPlayingClient");
    clientBundle = dlsym(h, "MRNowPlayingClientGetBundleIdentifier");
    sendCommand = dlsym(h, "MRMediaRemoteSendCommand");
    setElapsed = dlsym(h, "MRMediaRemoteSetElapsedTime");
    if (!getInfo || !getPlaying || !sendCommand) { emit(@{@"error": @"MediaRemote symbols missing"}); return; }

    dispatch_queue_t q = dispatch_queue_create("wd.stdin", DISPATCH_QUEUE_SERIAL);
    dispatch_async(q, ^{
        char buf[256];
        while (fgets(buf, sizeof buf, stdin)) handle([[NSString stringWithUTF8String:buf] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]);
        _exit(0); // the app closed our stdin: stop
    });
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(t, DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC, 100 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(t, ^{ tick(); });
    dispatch_resume(t);
    CFRunLoopRun();
}
