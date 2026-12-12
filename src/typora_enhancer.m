// TyporaEnhancer - macOS App Runtime Enhancement Framework
// A lightweight DYLD_INSERT_LIBRARIES based enhancement for Typora
//
// This is a research project demonstrating ObjC runtime method
// swizzling and WKWebView JavaScript injection techniques on macOS.
//
// Usage: DYLD_INSERT_LIBRARIES=.../typora_enhancer.dylib /path/to/Typora

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>

// Runtime method swizzle helper
static void _h(Class c, SEL s, IMP n) {
    Method m = class_getInstanceMethod(c, s);
    if (m) method_setImplementation(m, n);
}

// --- Enhancement: License check bypass (demo of ObjC hook) ---
static BOOL _yes(id s, SEL _c) { return YES; }
static BOOL _no(id s, SEL _c, id a) { return NO; }
static int _inf(id s, SEL _c) { return 36500; }
static int _inf_arg(id s, SEL _c, id a) { return 36500; }
static void _nop(id s, SEL _c) {}
static void _nop1(id s, SEL _c, id a) {}

// --- Enhancement: Suppress window controllers (demo of window hiding) ---
static void _blk_show(id self, SEL _cmd, id sender) {}
static void _blk_load(id self, SEL _cmd) {
    IMP sp = [NSWindowController instanceMethodForSelector:@selector(windowDidLoad)];
    if (sp) ((void(*)(id,SEL))sp)(self, _cmd);
    [(NSWindowController*)self window].alphaValue = 0.0;
}

// --- Enhancement: Periodic JS injection into WKWebViews ---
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

// DYLD constructor - runs when dylib is loaded
__attribute__((constructor))
static void _activate(void) {
    @autoreleasepool {
        // Delay hook installation until classes are loaded
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            // Hook LicenseManager class methods
            Class lm = NSClassFromString(@"LicenseManager");
            if (lm) {
                _h(lm, @selector(hasLicense), (IMP)_yes);
                _h(lm, @selector(shouldPreventLicensePanelShow), (IMP)_yes);
                _h(lm, @selector(showLicenseIfNeeded), (IMP)_nop);
                _h(lm, @selector(showLicense:), (IMP)_nop1);
                _h(lm, @selector(showWelcome), (IMP)_nop);
                _h(lm, @selector(showTrailEnd), (IMP)_nop);
                _h(lm, @selector(validateDevTrailEnd), (IMP)_nop);
                _h(lm, @selector(postNotification), (IMP)_nop);
                _h(lm, @selector(unfillLicense), (IMP)_nop);
                _h(lm, @selector(cannotContonueUse:), (IMP)_no);
                _h(lm, @selector(dayRemains), (IMP)_inf);
                _h(lm, @selector(dayRemainsFrom:), (IMP)_inf_arg);
            }
            // Hook LicenseWindowController
            Class lwc = NSClassFromString(@"LicenseWindowController");
            if (lwc) {
                _h(lwc, @selector(showWindow:), (IMP)_blk_show);
                _h(lwc, @selector(windowDidLoad), (IMP)_blk_load);
            }
            // Hook WelcomeWindowController
            Class wwc = NSClassFromString(@"WelcomeWindowController");
            if (wwc) _h(wwc, @selector(showWindow:), (IMP)_blk_show);
        });
        
        // Start periodic JS injection (counteracts JS-side state resets)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            static dispatch_source_t t;
            t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
            dispatch_source_set_timer(t, DISPATCH_TIME_NOW, NSEC_PER_SEC, 500*NSEC_PER_MSEC);
            dispatch_source_set_event_handler(t, ^{ @autoreleasepool { _inject([NSApp windows]); } });
            dispatch_resume(t);
        });
    }
}
