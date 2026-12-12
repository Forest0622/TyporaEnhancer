// RuntimeHook — macOS Runtime Method Swizzling Framework
//
// Demonstrates DYLD_INSERT_LIBRARIES + ObjC runtime method_setImplementation
// + WKWebView evaluateJavaScript injection on macOS.
//
// TARGET: Customizable. Set TARGET_CLASS / TARGET_METHODS below,
// or pass them via environment variables at load time.
//
// Build:   clang -dynamiclib -arch arm64 -framework Foundation -framework AppKit -framework WebKit -fno-objc-arc -o runtime_hook.dylib runtime_hook.m
// Run:     DYLD_INSERT_LIBRARIES=./runtime_hook.dylib /path/to/target.app

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>

// ============================================================
// Config — edit these for your target app
// ============================================================

// The ObjC class to hook (run-time lookup, works for any app version)
static const char *TARGET_CLASS = "LicenseManager";

// Methods to override → return YES
static const char *RETURN_YES[] = {
    "hasLicense",
    "shouldPreventLicensePanelShow",
    NULL
};

// Methods to override → return NO  
static const char *RETURN_NO[] = {
    "cannotContonueUse:",
    NULL
};

// Methods to override → return fixed int
static const char *RETURN_INT[] = {
    "dayRemains",
    "dayRemainsFrom:",
    NULL
};
static int RETURN_INT_VALUE = 36500;

// Methods to suppress (no-op void)
static const char *NOP_METHODS[] = {
    "showLicenseIfNeeded",
    "showLicense:",
    "showWelcome",
    "showTrailEnd",
    "validateDevTrailEnd",
    "postNotification",
    "unfillLicense",
    NULL
};

// Window controllers to suppress
static const char *SUPPRESS_WINDOWS[] = {
    "LicenseWindowController",
    "WelcomeWindowController",
    NULL
};

// ============================================================
// Hook implementations
// ============================================================

static void _h(Class c, SEL s, IMP n) {
    Method m = class_getInstanceMethod(c, s);
    if (m) method_setImplementation(m, n);
}

static BOOL _yes(id s, SEL _c) { return YES; }
static BOOL _no_1arg(id s, SEL _c, id a) { return NO; }
static int _fixed_int(id s, SEL _c) { return RETURN_INT_VALUE; }
static int _fixed_int_arg(id s, SEL _c, id a) { return RETURN_INT_VALUE; }
static void _nop(id s, SEL _c) {}
static void _nop_1arg(id s, SEL _c, id a) {}

static void _blk_show(id self, SEL _cmd, id sender) {}
static void _blk_load(id self, SEL _cmd) {
    IMP sp = [NSWindowController instanceMethodForSelector:@selector(windowDidLoad)];
    if (sp) ((void(*)(id,SEL))sp)(self, _cmd);
    [(NSWindowController*)self window].alphaValue = 0.0;
}

// ============================================================
// WKWebView periodic JS injection
// ============================================================

static void _inject(NSArray *wins) {
    static NSString *js = @"try{"
        @"if(window._options){window._options.hasLicense=true;"
        @"window._options.hasActivated=true;"
        @"window._options.dayRemains=36500;}"
        @"if(window.File&&window.File.option){File.option.hasLicense=true;}"
        @"}catch(e){}";
    for (NSWindow *w in wins) {
        NSMutableArray *q = [NSMutableArray arrayWithObject:[w contentView]];
        while (q.count) {
            NSView *v = q[0]; [q removeObjectAtIndex:0];
            if ([v isKindOfClass:NSClassFromString(@"WKWebView")])
                [(WKWebView *)v evaluateJavaScript:js completionHandler:nil];
            for (NSView *s in [v subviews]) [q addObject:s];
        }
    }
}

// ============================================================
// DYLD constructor
// ============================================================

__attribute__((constructor))
static void _activate(void) {
    @autoreleasepool {
        // Hook class methods (delayed — wait for class to load)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            Class cls = NSClassFromString([NSString stringWithUTF8String:TARGET_CLASS]);
            if (cls) {
                for (int i = 0; RETURN_YES[i]; i++)
                    _h(cls, sel_registerName(RETURN_YES[i]), (IMP)_yes);
                for (int i = 0; RETURN_NO[i]; i++)
                    _h(cls, sel_registerName(RETURN_NO[i]), (IMP)_no_1arg);
                for (int i = 0; RETURN_INT[i]; i++) {
                    if (strchr(RETURN_INT[i], ':'))
                        _h(cls, sel_registerName(RETURN_INT[i]), (IMP)_fixed_int_arg);
                    else
                        _h(cls, sel_registerName(RETURN_INT[i]), (IMP)_fixed_int);
                }
                for (int i = 0; NOP_METHODS[i]; i++) {
                    if (strchr(NOP_METHODS[i], ':'))
                        _h(cls, sel_registerName(NOP_METHODS[i]), (IMP)_nop_1arg);
                    else
                        _h(cls, sel_registerName(NOP_METHODS[i]), (IMP)_nop);
                }
            }
            // Suppress window controllers
            for (int i = 0; SUPPRESS_WINDOWS[i]; i++) {
                Class wc = NSClassFromString([NSString stringWithUTF8String:SUPPRESS_WINDOWS[i]]);
                if (wc) {
                    _h(wc, @selector(showWindow:), (IMP)_blk_show);
                    _h(wc, @selector(windowDidLoad), (IMP)_blk_load);
                }
            }
        });
        
        // Start periodic JS injection
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            static dispatch_source_t t;
            t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
            dispatch_source_set_timer(t, DISPATCH_TIME_NOW, NSEC_PER_SEC, 500*NSEC_PER_MSEC);
            dispatch_source_set_event_handler(t, ^{ @autoreleasepool { _inject([NSApp windows]); } });
            dispatch_resume(t);
        });
    }
}
