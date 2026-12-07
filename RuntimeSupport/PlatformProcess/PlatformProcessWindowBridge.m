// SPDX-License-Identifier: MPL-2.0

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <pthread.h>
#include <stdio.h>
#include <unistd.h>

/*
 * Process-local macOS presentation policy for Arknights' PlatformProcess.
 *
 * Window position remains owned by Wine and the Win32 wrapper. Keeping Cocoa
 * and Win32 coordinates in sync is essential because winemac.drv converts
 * global mouse coordinates back through the Windows window rectangle before
 * dispatching an input event. This bridge therefore changes only presentation:
 * Dock visibility, Spaces behavior, transparency, stacking above the game, and the rounded crop.
 */

static const volatile char launcher_marker[] = "Arknights Client PlatformProcess window bridge";
static dispatch_source_t presentation_timer;
static char notice_mask_key;
static CGWindowID tracked_game_window;
static unsigned int game_search_countdown;
static BOOL notice_hidden;
static CGWindowID logged_game_window;
static pid_t game_process;
static CGWindowID logged_notice_window;
static pthread_mutex_t swizzle_lock = PTHREAD_MUTEX_INITIALIZER;
static BOOL (*original_set_activation_policy)(id, SEL, NSApplicationActivationPolicy);
static void (*original_draw_rect)(id, SEL, NSRect);

/* Wine starts with LSUIElement enabled, then requests Regular when showing its first
 * window. Keep that request accessory-only before AppKit can publish a Dock tile;
 * repairing the policy from the presentation timer is already too late. The bridge
 * is injected only into the notice helper, so the game's own Dock policy is untouched. */
static BOOL
set_activation_policy(id application, SEL selector, NSApplicationActivationPolicy policy) {
	BOOL (*original)(id, SEL, NSApplicationActivationPolicy);
	if (policy == NSApplicationActivationPolicyRegular) {
		policy = NSApplicationActivationPolicyAccessory;
	}
	pthread_mutex_lock(&swizzle_lock);
	original = original_set_activation_policy;
	pthread_mutex_unlock(&swizzle_lock);
	return original != NULL ? original(application, selector, policy) : NO;
}

struct game_window {
	CGWindowID number;
	pid_t process_id;
};

/* Scans on-screen windows for the largest one owned by a process whose name (or window
 * name) starts with "Arknights", excluding both this process itself and the SwiftUI
 * launcher (which is also named "Arknights Client" and would otherwise self-match). */
static struct game_window game_window_info(void) {
	CFArrayRef windows = CGWindowListCopyWindowInfo(
	    kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
	struct game_window result = {kCGNullWindowID, 0};
	CGFloat largest_area = 0.0;

	if (windows == NULL)
		return result;
	for (NSDictionary *description in (__bridge NSArray *)windows) {
		NSNumber *owner_pid = description[(id)kCGWindowOwnerPID];
		NSNumber *layer = description[(id)kCGWindowLayer];
		NSString *owner_name = description[(id)kCGWindowOwnerName];
		NSString *name = description[(id)kCGWindowName];
		NSDictionary *bounds_description = description[(id)kCGWindowBounds];
		CGRect bounds;
		CGFloat area;

		if (owner_pid.intValue == getpid())
			continue;
		if (layer.integerValue < 0)
			continue;

		// Skip this launcher's own window, titled "Arknights Client".
		if ([owner_name isEqualToString:@"Arknights Client"] ||
		    [name isEqualToString:@"Arknights Client"]) {
			continue;
		}
		if (![owner_name hasPrefix:@"Arknights"] && ![name hasPrefix:@"Arknights"]) {
			continue;
		}
		if (!CGRectMakeWithDictionaryRepresentation(
		        (__bridge CFDictionaryRef)bounds_description, &bounds))
			continue;
		area = bounds.size.width * bounds.size.height;
		if (area <= largest_area)
			continue;
		largest_area = area;
		result.number = [description[(id)kCGWindowNumber] unsignedIntValue];
		result.process_id = owner_pid.intValue;
	}
	CFRelease(windows);
	return result;
}

/* Applies a rounded-rect clip mask to `view`, caching the CAShapeLayer via an associated
 * object and skipping regeneration when the bounds haven't changed, since this runs on
 * every presentation tick. Insets the visible rect by 1pt so the rounded edge doesn't show
 * a hairline of the window's square backing behind it. */
static void apply_notice_mask(NSView *view) {
	CAShapeLayer *mask;
	CGRect bounds;
	CGRect visible_bounds;
	CGPathRef path;

	if (view == nil)
		return;
	view.wantsLayer = YES;
	bounds = view.bounds;
	mask = objc_getAssociatedObject(view, &notice_mask_key);
	if (mask != nil && CGRectEqualToRect(mask.frame, bounds))
		return;
	if (mask == nil) {
		mask = [CAShapeLayer layer];
		objc_setAssociatedObject(view, &notice_mask_key, mask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}
	visible_bounds = bounds;
	visible_bounds.size.width = MAX(0.0, visible_bounds.size.width - 1.0);
	visible_bounds.size.height = MAX(0.0, visible_bounds.size.height - 1.0);
	if (!view.layer.geometryFlipped)
		visible_bounds.origin.y += 1.0;
	mask.frame = bounds;
	path = CGPathCreateWithRoundedRect(visible_bounds, 9.0, 9.0, NULL);
	mask.path = path;
	CGPathRelease(path);
	view.layer.mask = mask;
	view.clipsToBounds = YES;
}

/* Returns whether `layer` or a descendant is a CAMetalLayer. */
static BOOL layer_hosts_metal(CALayer *layer) {
	if ([layer isKindOfClass:[CAMetalLayer class]])
		return YES;
	for (CALayer *sublayer in layer.sublayers) {
		if (layer_hosts_metal(sublayer))
			return YES;
	}
	return NO;
}

/* Qt and CEF render the notice through a D3D swapchain that Wine presents in a
 * CAMetalLayer. Its drawable keeps the page's alpha, so the transparent backdrop can show
 * the game's own blurred frame, but a CAMetalLayer is opaque by default and the swapchain
 * can reset it. Behind it, Wine's GDI window surface (initialised to opaque white) fills
 * the enclosing views, so their contents are dropped once a Metal layer covers them.
 * Returns whether `layer` hosts a Metal layer. */
static BOOL clear_metal_backdrop(CALayer *layer) {
	BOOL hosts_metal = NO;

	if ([layer isKindOfClass:[CAMetalLayer class]]) {
		if (layer.opaque)
			layer.opaque = NO;
		if (layer.backgroundColor != NULL)
			layer.backgroundColor = NULL;
		return YES;
	}
	for (CALayer *sublayer in layer.sublayers)
		hosts_metal |= clear_metal_backdrop(sublayer);
	if (hosts_metal && layer.contents != nil)
		layer.contents = nil;
	return hosts_metal;
}

/* Skips Wine's surface painting in a view that hosts the notice's Metal layer; see
 * clear_metal_backdrop. Other Wine views draw as usual. */
static void draw_wine_content_view(id view, SEL selector, NSRect rect) {
	void (*original)(id, SEL, NSRect);
	if (layer_hosts_metal(((NSView *)view).layer))
		return;
	pthread_mutex_lock(&swizzle_lock);
	original = original_draw_rect;
	pthread_mutex_unlock(&swizzle_lock);
	if (original != NULL)
		original(view, selector, rect);
}

/* Wine's AppKit classes live in winemac.so, which loads after this bridge. */
static void install_draw_rect_hook(void) {
	Class content_view_class;
	Method method;

	pthread_mutex_lock(&swizzle_lock);
	if (original_draw_rect != NULL) {
		pthread_mutex_unlock(&swizzle_lock);
		return;
	}
	content_view_class = objc_getClass("WineContentView");
	method = content_view_class ? class_getInstanceMethod(content_view_class, @selector(drawRect:))
	                            : NULL;
	if (method == NULL) {
		pthread_mutex_unlock(&swizzle_lock);
		return;
	}
	original_draw_rect = (void (*)(id, SEL, NSRect))method_setImplementation(
	    method, (IMP)draw_wine_content_view);
	pthread_mutex_unlock(&swizzle_lock);
}

/* The core presentation policy, reapplied every tick since Wine's window server can revert
 * these at any time: joins all Spaces without forcing a Space switch, enables Wine's input
 * path, and keeps the AppKit panel non-activating. WineBaseView already accepts first mouse,
 * so Qt receives the initial click without turning this separate helper into the foreground
 * application and making the game redraw its focus transition. The private activation
 * selector mirrors Wine's own workaround for AppKit not updating the WindowServer tag when
 * NSWindowStyleMaskNonactivatingPanel changes after window creation. Presentation remains
 * transparent so only the masked Qt content shows instead of a solid black surface. */
static void configure_window(NSWindow *window) {
	NSWindowCollectionBehavior behavior = window.collectionBehavior;
	NSView *content = window.contentView;
	NSView *frame = content.superview;
	SEL selector;
	BOOL restored_nonactivating_style = NO;

	behavior &= ~NSWindowCollectionBehaviorFullScreenPrimary;
	behavior |= NSWindowCollectionBehaviorCanJoinAllSpaces |
	            NSWindowCollectionBehaviorFullScreenAuxiliary |
	            NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
	if (window.collectionBehavior != behavior)
		window.collectionBehavior = behavior;

	window.hidesOnDeactivate = NO;

	selector = NSSelectorFromString(@"setNoForeground:");
	if ([window respondsToSelector:selector]) {
		((void (*)(id, SEL, BOOL))objc_msgSend)(window, selector, NO);
	}
	selector = NSSelectorFromString(@"setDisabled:");
	if ([window respondsToSelector:selector]) {
		((void (*)(id, SEL, BOOL))objc_msgSend)(window, selector, NO);
	}
	selector = NSSelectorFromString(@"setPreventsAppActivation:");
	if ([window respondsToSelector:selector]) {
		((void (*)(id, SEL, BOOL))objc_msgSend)(window, selector, YES);
	}
	if ((window.styleMask & NSWindowStyleMaskNonactivatingPanel) == 0) {
		window.styleMask |= NSWindowStyleMaskNonactivatingPanel;
		restored_nonactivating_style = YES;
	}
	selector = NSSelectorFromString(@"_setPreventsActivation:");
	if ([window respondsToSelector:selector]) {
		((void (*)(id, SEL, BOOL))objc_msgSend)(window, selector, YES);
	}
	if (restored_nonactivating_style && content.acceptsFirstResponder) {
		[window makeFirstResponder:content];
	}
	if (window.ignoresMouseEvents != notice_hidden)
		window.ignoresMouseEvents = notice_hidden;
	if (window.hasShadow)
		window.hasShadow = NO;
	if (![window.backgroundColor isEqual:NSColor.clearColor]) {
		window.backgroundColor = NSColor.clearColor;
	}
	if (window.opaque)
		window.opaque = NO;
	if (content != nil) {
		content.wantsLayer = YES;
		content.layer.opaque = NO;
		content.layer.backgroundColor = NSColor.clearColor.CGColor;
	}
	if (frame != nil) {
		frame.wantsLayer = YES;
		frame.layer.opaque = NO;
		frame.layer.backgroundColor = NSColor.clearColor.CGColor;
	}
	apply_notice_mask(frame != nil ? frame : content);
	install_draw_rect_hook();
	clear_metal_backdrop((frame != nil ? frame : content).layer);

	if (logged_notice_window != window.windowNumber) {
		fprintf(
		    stderr,
		    "platform-window-bridge: configured notice=%ld class=%s nonactivating=%d "
		    "firstMouse=%d canKey=%d active=%d\n",
		    (long)window.windowNumber,
		    class_getName(window.class),
		    (window.styleMask & NSWindowStyleMaskNonactivatingPanel) != 0,
		    [content acceptsFirstMouse:nil],
		    window.canBecomeKeyWindow,
		    NSApp.active);
		logged_notice_window = window.windowNumber;
	}
}

/* Picks the largest visible window this process owns that's at least 400x300 — the same
 * size heuristic PlatformProcessShim.c uses on the Win32 side — to identify the actual
 * notice window among any incidental smaller windows Qt creates. */
static NSWindow *notice_window(void) {
	NSWindow *candidate = nil;

	for (NSWindow *window in NSApp.windows) {
		if (!window.visible || window.frame.size.width < 400 || window.frame.size.height < 300) {
			continue;
		}
		if (candidate == nil || window.frame.size.width * window.frame.size.height >
		                            candidate.frame.size.width * candidate.frame.size.height) {
			candidate = window;
		}
	}
	return candidate;
}

enum {
	/* Ticks between full window-list scans while no game window is tracked (about 250 ms). */
	GAME_SEARCH_INTERVAL_TICKS = 15,
};

struct game_state {
	BOOL exists;
	BOOL on_screen;
	NSInteger layer;
};

/* Reads only the tracked game window from the WindowServer. Asking for one window is cheap
 * enough for every tick, unlike a full on-screen window list. A minimized game, a game on
 * another Space, and a hidden game all report off screen. */
static struct game_state tracked_game_state(CGWindowID number) {
	struct game_state state = {NO, NO, 0};
	CFArrayRef windows = CGWindowListCopyWindowInfo(kCGWindowListOptionIncludingWindow, number);

	if (windows == NULL)
		return state;
	if (CFArrayGetCount(windows) > 0) {
		NSDictionary *description = ((__bridge NSArray *)windows).firstObject;

		state.exists = YES;
		state.on_screen = [description[(id)kCGWindowIsOnscreen] boolValue];
		state.layer = [description[(id)kCGWindowLayer] integerValue];
	}
	CFRelease(windows);
	return state;
}

/* Returns whether the window directly below the notice is the game window. */
static BOOL notice_is_directly_above(NSWindow *window, CGWindowID game) {
	CFArrayRef below =
	    CGWindowListCreate(kCGWindowListOptionOnScreenBelowWindow, (CGWindowID)window.windowNumber);
	BOOL result = NO;

	if (below == NULL)
		return NO;
	if (CFArrayGetCount(below) > 0)
		result = (CGWindowID)(uintptr_t)CFArrayGetValueAtIndex(below, 0) == game;
	CFRelease(below);
	return result;
}

/* Hides the notice without ordering it out. Wine owns the window's visibility and its window
 * alpha (layered-window opacity and fades), so the bridge fades only the frame view and lets
 * clicks pass through while the game is not on screen. */
static void set_notice_hidden(NSWindow *window, BOOL hidden) {
	NSView *frame = window.contentView.superview ?: window.contentView;
	CGFloat alpha = hidden ? 0.0 : 1.0;

	notice_hidden = hidden;
	if (frame.alphaValue != alpha)
		frame.alphaValue = alpha;
	if (window.ignoresMouseEvents != hidden)
		window.ignoresMouseEvents = hidden;
}

/* Runs on every presentation timer tick: locates and reconfigures the notice window, and
 * stacks it directly above the game window at the game's own window level. The notice then
 * behaves like part of the game: other apps can cover it, and it hides while the game is
 * minimized, hidden, or on another Space. A fixed level above the fullscreen shielding
 * window, with an order-front on every tick, kept the notice above every window on the Mac. */
static void maintain_presentation(void) {
	NSWindow *window = notice_window();
	struct game_state game = {NO, NO, 0};

	if (window == nil)
		return;

	if (tracked_game_window != kCGNullWindowID) {
		game = tracked_game_state(tracked_game_window);
		if (!game.exists)
			tracked_game_window = kCGNullWindowID;
	}
	if (tracked_game_window == kCGNullWindowID) {
		if (game_search_countdown > 0) {
			game_search_countdown--;
		} else {
			struct game_window found = game_window_info();

			game_search_countdown = GAME_SEARCH_INTERVAL_TICKS;
			if (found.number != kCGNullWindowID) {
				tracked_game_window = found.number;
				game = tracked_game_state(found.number);
				/* Clicks on the notice need the game's process, which the pairing log stops
				 * reporting after its first hit. */
				game_process = found.process_id;
				if (logged_game_window != found.number) {
					fprintf(
					    stderr,
					    "platform-window-bridge: found notice=%ld game=%u pid=%d\n",
					    (long)window.windowNumber,
					    found.number,
					    found.process_id);
					logged_game_window = found.number;
				}
			}
		}
	}

	/* Until the game window is known, leave the notice at Wine's own level and order. */
	if (tracked_game_window == kCGNullWindowID) {
		set_notice_hidden(window, NO);
		configure_window(window);
		return;
	}

	set_notice_hidden(window, !game.on_screen);
	configure_window(window);
	if (!game.on_screen)
		return;

	if (window.level != (NSWindowLevel)game.layer)
		window.level = (NSWindowLevel)game.layer;
	if (!notice_is_directly_above(window, tracked_game_window))
		[window orderWindow:NSWindowAbove relativeTo:(NSInteger)tracked_game_window];
}

/* The notice is a non-activating panel in its own process, so a click on it never brings
 * the game forward when another app is active; only the game's title bar would. A click
 * is a user request, so the helper may activate itself and hand activation straight to
 * the game. */
static void activate_game_for_click(void) {
	NSRunningApplication *game;

	if (game_process <= 0)
		return;
	game = [NSRunningApplication runningApplicationWithProcessIdentifier:game_process];
	if (game == nil || game.active)
		return;
	[NSApp activate];
	[NSApp yieldActivationToApplication:game];
	[game activateFromApplication:NSRunningApplication.currentApplication options:0];
}

static void install_click_activation(void) {
	[NSEvent
	    addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown |
	                                         NSEventMaskOtherMouseDown
	                                 handler:^NSEvent *(NSEvent *event) {
		                               activate_game_for_click();
		                               return event;
	                                 }];
}

/* Entry point: runs automatically when Wine loads this dylib (see PlatformProcessShim.c's
 * __CX_UNIX_DYLD_INSERT_LIBRARIES injection). Starts a ~60 FPS presentation timer on the
 * main queue; the short 2ms leeway keeps notice tracking smooth during game-window
 * dragging instead of visibly lagging behind it. */
__attribute__((constructor)) static void install_platform_process_bridge(void) {
	if (launcher_marker[0] == '\0')
		return;
	/* AppKit is a dependency of this dylib. Install synchronously without creating
	 * NSApplication or waiting for the main queue, before Wine starts presenting UI. */
	Method method =
	    class_getInstanceMethod(objc_getClass("NSApplication"), @selector(setActivationPolicy:));
	if (method == NULL) {
		fprintf(stderr, "platform-window-bridge: activation policy method unavailable\n");
		return;
	}
	pthread_mutex_lock(&swizzle_lock);
	original_set_activation_policy =
	    (BOOL (*)(id, SEL, NSApplicationActivationPolicy))method_setImplementation(
	        method, (IMP)set_activation_policy);
	pthread_mutex_unlock(&swizzle_lock);
	fprintf(
	    stderr,
	    "platform-window-bridge: loaded pid=%d process=%s\n",
	    getpid(),
	    NSProcessInfo.processInfo.processName.UTF8String);

	dispatch_async(dispatch_get_main_queue(), ^{
	  install_click_activation();
	  presentation_timer =
		  dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
	  dispatch_source_set_timer(
		  presentation_timer,
		  dispatch_time(DISPATCH_TIME_NOW, 0),
		  NSEC_PER_MSEC * 16,
		  NSEC_PER_MSEC * 2);
	  dispatch_source_set_event_handler(presentation_timer, ^{
		maintain_presentation();
	  });
	  dispatch_resume(presentation_timer);
	});
}
