/*
 * ios_addons.m — vkquake-ios overlay 0041: the HTTPS transport behind upstream's
 * mod browser (Quake/content/addons.c, vkQuake 1.38.0+).
 *
 * Upstream downloads catalogues and mods with libcurl from an SDL worker thread;
 * iOS/visionOS has no libcurl in this build. Patch 0041 swaps ONLY the transport
 * (Addons_Download) for IOS_AddonsFetch below. Everything else — size limits,
 * SHA-256, staging, unzip, receipts, the update/rollback dance — stays upstream's.
 *
 * THE CONTRACT
 *
 *   IOS_AddonsFetch is called on addons.c's worker thread and blocks there, just
 *   like curl_easy_perform. Its write/progress callbacks run on THAT thread only:
 *   NSURLSession's delegate queue hands each received chunk across and waits until
 *   the worker has written it (backpressure: a several-hundred-MB mod is never
 *   buffered in memory, and the socket is not read faster than the disk takes it).
 *   Nothing here touches the engine, and nothing here runs on the main thread.
 *
 *   Options mirror upstream's curl setup: HTTPS only, every redirect included
 *   (https -> http is refused), at most 10 redirects, HTTP 200 required, about
 *   10 s to the first byte, abort after 10 s without data, total size from
 *   Content-Length, User-Agent "vkQuake", prompt cancel (polled every 100 ms, also
 *   while nothing arrives). The request asks for identity encoding so the body is
 *   the file's real bytes and Content-Length counts the same bytes the worker sees
 *   (NSURLSession would otherwise request gzip and inflate it transparently).
 *
 *   The stall clock does not count time the process spent suspended: if the
 *   worker loop's 100 ms tick comes back seconds late, the app was frozen, and a
 *   connection that survives the suspension keeps going.
 *
 * Also here: a background-task assertion around a worker job (a short app switch
 * does not freeze a transfer or an install) and a launch-time sweep of staging
 * directories left by a killed app, which the Files app would never show.
 */
#import <Foundation/Foundation.h>
#include <TargetConditionals.h>
#include <os/lock.h>
#include <stdatomic.h>
#include <time.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#endif

#if !__has_feature(objc_arc)
#error ios_addons.m requires ARC
#endif

#define VKQ_ADDONS_MAX_REDIRECTS 10
#define VKQ_ADDONS_STALL_SECONDS 10.0
#define VKQ_ADDONS_TICK_NS		 (100 * NSEC_PER_MSEC)

typedef size_t (*vkq_addons_write_t) (void *data, size_t size, size_t count, void *context);
typedef int (*vkq_addons_progress_t) (void *context, long long total);

static double vkq_addons_now (void)
{
	struct timespec ts;
	clock_gettime (CLOCK_MONOTONIC_RAW, &ts);
	return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

// ---------------------------------------------------------------------------
// One transfer. Shared between the delegate queue and the blocked worker; every
// field crossing that line is under `lock` or atomic.
// ---------------------------------------------------------------------------
@interface VKQAddonsTransfer : NSObject <NSURLSessionDataDelegate>
{
  @public
	os_unfair_lock		 lock;
	dispatch_semaphore_t wake;	   // delegate -> worker: something happened
	dispatch_semaphore_t consumed; // worker -> delegate: the pending chunk is written
	NSData				*pending;  // a chunk waiting for the worker (under lock)
	BOOL				 finished; // didCompleteWithError ran (under lock)
	NSError				*error;	   // its error (under lock)
	NSString			*refusal;  // our own reason for stopping (under lock)
	long				 status;   // HTTP status of the final response (under lock)
	long long			 total;	   // Content-Length, -1 unknown (under lock)
	int					 redirects;
	atomic_bool			 stop;	   // the worker is done with data: drop, never wait
	atomic_uint			 events;   // response/redirect/data counter for the stall clock
}
@end

@implementation VKQAddonsTransfer

- (instancetype)init
{
	if ((self = [super init]))
	{
		lock = OS_UNFAIR_LOCK_INIT;
		wake = dispatch_semaphore_create (0);
		consumed = dispatch_semaphore_create (0);
		status = 0;
		total = -1;
		atomic_init (&stop, false);
		atomic_init (&events, 0);
	}
	return self;
}

- (void)refuse:(NSString *)reason
{
	os_unfair_lock_lock (&lock);
	if (!refusal)
		refusal = reason;
	os_unfair_lock_unlock (&lock);
}

- (void)URLSession:(NSURLSession *)session
				  dataTask:(NSURLSessionDataTask *)dataTask
		didReceiveResponse:(NSURLResponse *)response
		 completionHandler:(void (^) (NSURLSessionResponseDisposition))completionHandler
{
	NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
	long			   code = http ? (long)http.statusCode : 0;
	NSString		  *encoding = [http valueForHTTPHeaderField:@"Content-Encoding"];
	BOOL			   identity = !encoding.length || [encoding caseInsensitiveCompare:@"identity"] == NSOrderedSame;
	os_unfair_lock_lock (&lock);
	status = code;
	// A body the server compressed anyway is inflated by NSURLSession, so its
	// Content-Length would not count the bytes delivered: report "unknown". An
	// error page's length is not the file's either.
	total = identity && code == 200 ? response.expectedContentLength : -1;
	os_unfair_lock_unlock (&lock);
	if (code != 200)
		[self refuse:[NSString stringWithFormat:@"HTTP %ld", code]];
	atomic_fetch_add (&events, 1);
	dispatch_semaphore_signal (wake);
	completionHandler (code == 200 ? NSURLSessionResponseAllow : NSURLSessionResponseCancel);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data
{
	if (atomic_load (&stop) || !data.length)
		return;
	os_unfair_lock_lock (&lock);
	pending = data;
	os_unfair_lock_unlock (&lock);
	atomic_fetch_add (&events, 1);
	dispatch_semaphore_signal (wake);
	// Backpressure: no further delegate callback (and no further socket read
	// past the session's small buffer) until the worker has written this chunk.
	// The worker never leaves without signalling a chunk it took, and signals
	// once more when it abandons the transfer, so this wait always returns.
	dispatch_semaphore_wait (consumed, DISPATCH_TIME_FOREVER);
}

- (void)URLSession:(NSURLSession *)session
						  task:(NSURLSessionTask *)task
	willPerformHTTPRedirection:(NSHTTPURLResponse *)response
					newRequest:(NSURLRequest *)request
			 completionHandler:(void (^) (NSURLRequest *))completionHandler
{
	atomic_fetch_add (&events, 1);
	dispatch_semaphore_signal (wake);
	if (++redirects > VKQ_ADDONS_MAX_REDIRECTS)
	{
		[self refuse:[NSString stringWithFormat:@"more than %d redirects", VKQ_ADDONS_MAX_REDIRECTS]];
		[task cancel];
		completionHandler (nil);
		return;
	}
	if ([request.URL.scheme caseInsensitiveCompare:@"https"] != NSOrderedSame)
	{
		[self refuse:[NSString stringWithFormat:@"redirect to non-HTTPS URL refused (%@)", request.URL.scheme ?: @"?"]];
		[task cancel];
		completionHandler (nil);
		return;
	}
	completionHandler (request);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)err
{
	os_unfair_lock_lock (&lock);
	finished = YES;
	error = err;
	os_unfair_lock_unlock (&lock);
	dispatch_semaphore_signal (wake);
}
@end

static void vkq_addons_copy_error (char *dst, size_t size, NSString *message)
{
	if (!dst || !size)
		return;
	const char *text = message.UTF8String ?: "unknown error";
	strlcpy (dst, text, size);
	// Foundation's sentences end in a period; addons.c prefixes "Download failed: ".
	size_t len = strlen (dst);
	if (len > 1 && dst[len - 1] == '.')
		dst[len - 1] = 0;
}

static NSString *vkq_addons_describe (NSError *error)
{
	if ([error.domain isEqualToString:NSURLErrorDomain])
		switch (error.code)
		{
		case NSURLErrorNotConnectedToInternet:
			return @"no internet connection";
		case NSURLErrorTimedOut:
			return @"timed out";
		default:
			break;
		}
	return error.localizedDescription ?: [NSString stringWithFormat:@"%@ error %ld", error.domain, (long)error.code];
}

/*
 * Blocking HTTPS GET. Returns 1 when the whole body of an HTTP 200 response was
 * handed to `write`; otherwise 0 with a readable reason in `error`.
 *   write    — called on this thread with each chunk; a short return aborts.
 *   progress — called on this thread about ten times a second with the total
 *              size (-1 until known); nonzero aborts (the cancel flag).
 */
int IOS_AddonsFetch (
	const char *url, vkq_addons_write_t write, vkq_addons_progress_t progress, void *context, char *error_out, size_t error_size)
{
	@autoreleasepool
	{
		if (error_out && error_size)
			error_out[0] = 0;
		if ([NSThread isMainThread])
		{
			vkq_addons_copy_error (error_out, error_size, @"internal error: download started on the main thread");
			return 0;
		}
		NSString *string = url ? [NSString stringWithUTF8String:url] : nil;
		NSURL	 *u = string ? [NSURL URLWithString:string] : nil;
		if (!u || !u.host.length)
		{
			vkq_addons_copy_error (error_out, error_size, @"invalid URL");
			return 0;
		}
		if ([u.scheme caseInsensitiveCompare:@"https"] != NSOrderedSame)
		{
			vkq_addons_copy_error (error_out, error_size, @"only HTTPS URLs are allowed");
			return 0;
		}

		NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
		cfg.waitsForConnectivity = NO; // a dead network fails now, it does not spin
		cfg.timeoutIntervalForRequest = 60.0; // backstop only; the 10 s clock is below
		cfg.timeoutIntervalForResource = 7 * 24 * 3600.0;
		cfg.URLCache = nil;
		cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
		cfg.HTTPShouldSetCookies = NO;
		cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
		cfg.HTTPCookieStorage = nil;
		cfg.URLCredentialStorage = nil;

		NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u];
		req.HTTPMethod = @"GET";
		req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
		[req setValue:@"vkQuake" forHTTPHeaderField:@"User-Agent"];
		[req setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];

		VKQAddonsTransfer *t = [VKQAddonsTransfer new];
		NSOperationQueue  *queue = [NSOperationQueue new];
		queue.maxConcurrentOperationCount = 1;
		queue.name = @"vkquake.addons.delegate";
		NSURLSession		 *session = [NSURLSession sessionWithConfiguration:cfg delegate:t delegateQueue:queue];
		NSURLSessionDataTask *task = [session dataTaskWithRequest:req];
		[task resume];

		NSString *failure = nil;	// set by the worker side (write, cancel, stall)
		BOOL	  cancelled = NO;
		BOOL	  responded = NO;
		unsigned  seen = 0;
		double	  last = vkq_addons_now ();
		double	  idle = 0.0;		// seconds without network activity, suspension excluded
		double	  stopped_idle = -1.0; // idle-equivalent time since we asked the task to stop

		for (;;)
		{
			dispatch_semaphore_wait (t->wake, dispatch_time (DISPATCH_TIME_NOW, VKQ_ADDONS_TICK_NS));

			NSData	 *chunk;
			BOOL	  done;
			long long total;
			long	  status;
			os_unfair_lock_lock (&t->lock);
			chunk = t->pending;
			t->pending = nil;
			done = t->finished;
			total = t->total;
			status = t->status;
			os_unfair_lock_unlock (&t->lock);
			if (status)
				responded = YES;

			if (chunk)
			{
				if (!atomic_load (&t->stop))
				{
					__block BOOL short_write = NO;
					[chunk enumerateByteRangesUsingBlock:^(const void *bytes, NSRange range, BOOL *halt) {
						if (write ((void *)bytes, 1, range.length, context) != range.length)
						{
							short_write = YES;
							*halt = YES;
						}
					}];
					if (short_write)
					{
						// addons.c's writer also refuses once the cancel flag is up.
						if (progress && progress (context, total))
							cancelled = YES;
						else
							failure = @"failed writing received data (disk full, or larger than allowed)";
						atomic_store (&t->stop, true);
						[task cancel];
					}
				}
				dispatch_semaphore_signal (t->consumed);
			}
			if (done)
				break;

			// The stall clock. A tick that returns much later than 100 ms means
			// this process was suspended (or the write above was slow); neither is
			// the network stalling, so that interval is not counted.
			double now = vkq_addons_now (), dt = now - last;
			last = now;
			unsigned ev = atomic_load (&t->events);
			if (dt > 1.0)
				dt = 0.0;
			if (ev != seen || chunk)
			{
				seen = ev;
				idle = 0.0;
			}
			else
				idle += dt;

			if (atomic_load (&t->stop))
			{
				// Asked to stop; completion normally follows within milliseconds.
				// If it never comes, give the transfer up rather than hang the job.
				if (stopped_idle < 0.0)
					stopped_idle = 0.0;
				stopped_idle += dt;
				if (stopped_idle > VKQ_ADDONS_STALL_SECONDS)
				{
					if (!failure && !cancelled)
						failure = @"transfer did not stop";
					break;
				}
				continue;
			}

			if (progress && progress (context, total))
			{
				cancelled = YES;
				atomic_store (&t->stop, true);
				[task cancel];
				continue;
			}
			if (idle > VKQ_ADDONS_STALL_SECONDS)
			{
				failure = responded ? @"transfer stalled (no data for 10 seconds)" : @"connection timed out (no response in 10 seconds)";
				atomic_store (&t->stop, true);
				[task cancel];
			}
		}

		// Release a delegate that may be parked on `consumed` if we left early,
		// then tear the session down (it retains its delegate until invalidated).
		atomic_store (&t->stop, true);
		dispatch_semaphore_signal (t->consumed);
		[session invalidateAndCancel];

		NSError	 *err;
		NSString *refusal;
		long	  status;
		BOOL	  finished;
		os_unfair_lock_lock (&t->lock);
		err = t->error;
		refusal = t->refusal;
		status = t->status;
		finished = t->finished;
		os_unfair_lock_unlock (&t->lock);

		if (cancelled)
		{
			vkq_addons_copy_error (error_out, error_size, @"cancelled");
			return 0;
		}
		if (failure)
		{
			vkq_addons_copy_error (error_out, error_size, failure);
			return 0;
		}
		if (refusal)
		{
			vkq_addons_copy_error (error_out, error_size, refusal);
			return 0;
		}
		if (!finished || err)
		{
			vkq_addons_copy_error (error_out, error_size, err ? vkq_addons_describe (err) : @"transfer did not finish");
			return 0;
		}
		if (status != 200)
		{
			vkq_addons_copy_error (error_out, error_size, [NSString stringWithFormat:@"HTTP %ld", status]);
			return 0;
		}
		return 1;
	}
}

/*
 * Background-task assertion around one worker job (catalogue fetch or install).
 * iOS otherwise freezes the app a few seconds after it leaves the foreground; with
 * the assertion a short app switch finishes the job. When the grant expires the
 * assertion is ended and the job simply pauses with the process — the install
 * only touches the mod directory in its final renames, so a kill while frozen
 * leaves at most a staging directory, which IOS_AddonsSweepStages removes.
 * beginBackgroundTask/endBackgroundTask are documented as safe off the main thread.
 */
#if TARGET_OS_IPHONE
// UIBackgroundTaskInvalid is an extern constant, not a static initializer.
static os_unfair_lock			vkq_addons_bg_lock = OS_UNFAIR_LOCK_INIT;
static UIBackgroundTaskIdentifier vkq_addons_bg_task;
static BOOL						vkq_addons_bg_held;

static void vkq_addons_bg_end (void)
{
	UIBackgroundTaskIdentifier ending = 0;
	BOOL					   held;
	os_unfair_lock_lock (&vkq_addons_bg_lock);
	held = vkq_addons_bg_held;
	if (held)
		ending = vkq_addons_bg_task;
	vkq_addons_bg_held = NO;
	os_unfair_lock_unlock (&vkq_addons_bg_lock);
	if (held && ending != UIBackgroundTaskInvalid)
		[[UIApplication sharedApplication] endBackgroundTask:ending];
}
#endif

void IOS_AddonsBackground (int active)
{
#if TARGET_OS_IPHONE
	vkq_addons_bg_end ();
	if (active)
	{
		// The expiration handler ends exactly the grant it belongs to, even if it
		// fires before the identifier below is recorded (it then finds held == NO
		// for a stale id and only ends its own).
		__block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
		task = [[UIApplication sharedApplication] beginBackgroundTaskWithName:@"vkQuake mod download"
															expirationHandler:^{
																os_unfair_lock_lock (&vkq_addons_bg_lock);
																if (vkq_addons_bg_held && vkq_addons_bg_task == task)
																	vkq_addons_bg_held = NO;
																os_unfair_lock_unlock (&vkq_addons_bg_lock);
																if (task != UIBackgroundTaskInvalid)
																	[[UIApplication sharedApplication] endBackgroundTask:task];
															}];
		if (task == UIBackgroundTaskInvalid)
			return;
		os_unfair_lock_lock (&vkq_addons_bg_lock);
		vkq_addons_bg_task = task;
		vkq_addons_bg_held = YES;
		os_unfair_lock_unlock (&vkq_addons_bg_lock);
	}
#else
	(void)active;
#endif
}

/*
 * Launch-time cleanup: addons.c stages every job in <basedir>/.vkquake-download-*
 * and removes it when the job ends — unless the app was killed first (swipe-kill,
 * jetsam while suspended). On iOS that directory is invisible in the Files app, so
 * a partial multi-hundred-MB download would sit in Documents forever. Called once
 * at Addons_Init, before any job exists. A stage holding "previous" is the old
 * version of a mod whose update could not be rolled back: user data, kept.
 */
void IOS_AddonsSweepStages (const char *basedir)
{
	@autoreleasepool
	{
		if (!basedir || !*basedir)
			return;
		NSFileManager *fm = [NSFileManager defaultManager];
		NSString	  *base = [fm stringWithFileSystemRepresentation:basedir length:strlen (basedir)];
		NSArray		  *names = [fm contentsOfDirectoryAtPath:base error:NULL];
		for (NSString *name in names)
		{
			if (![name hasPrefix:@".vkquake-download-"])
				continue;
			NSString	 *path = [base stringByAppendingPathComponent:name];
			NSDictionary *attrs = [fm attributesOfItemAtPath:path error:NULL]; // lstat: a link is not a directory
			if (![attrs[NSFileType] isEqualToString:NSFileTypeDirectory])
				continue;
			NSString *previous = [path stringByAppendingPathComponent:@"previous"];
			if ([fm attributesOfItemAtPath:previous error:NULL])
			{
				NSLog (@"[vkquake] addons: keeping %@ (holds a previous mod version that was not restored)", path);
				continue;
			}
			NSError *err = nil;
			if ([fm removeItemAtPath:path error:&err])
				NSLog (@"[vkquake] addons: removed unfinished download %@", path);
			else
				NSLog (@"[vkquake] addons: could not remove %@: %@", path, err.localizedDescription);
		}
	}
}
