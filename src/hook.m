// TyporaEnhancer — macOS Runtime Hook for Typora
//
// Strategy:
//   1. DYLD_INSERT_LIBRARIES injects this dylib at load time
//   2. ObjC runtime hooks LicenseManager → always return licensed
//   3. WKUserScript pre-injected into every WKWebView before React loads
//   4. NSWindow/NSAlert hooks block any remaining license popups
//
// Build:   make
// Install: bash install.sh

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>

// ============================================================
// Config
// ============================================================

static const char *TARGET_CLASS = "LicenseManager";

static const char *RETURN_YES[] = {
    "hasLicense",
    "shouldPreventLicensePanelShow",
    NULL
};

static const char *RETURN_NO[] = {
    "cannotContonueUse:",
    NULL
};

static const char *RETURN_INT[] = {
    "dayRemains",
    "dayRemainsFrom:",
    NULL
};
static int RETURN_INT_VALUE = 36500;

static const char *NOP_METHODS[] = {
    "showLicenseIfNeeded",
    "showLicense:",
    "showWelcome",
    "showWelcome:",
    "showTrailEnd",
    "validateDevTrailEnd",
    "postNotification",
    "unfillLicense",
    "displayIfNeeded",
    "showWhatsNew:",
    "showNeedEnableThisFeatureAlert",
    "showError:detail:",
    "showDialog:buttons:checkbox:callback:",
    NULL
};

static const char *BLOCK_ALERT[] = {
    "runModal",
    "runModalWithPrintInfo:",
    NULL
};

static const char *SUPPRESS_WINDOWS[] = {
    "LicenseWindowController",
    "WelcomeWindowController",
    NULL
};

// ============================================================
// Hook primitives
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
static NSInteger _runmodal_block(id s, SEL _c) { return 0; }
static NSInteger _runmodal_block_arg(id s, SEL _c, id a) { return 0; }

// ============================================================
// WKUserScript — pre-inject before React executes
// ============================================================

static NSString *_prefill_js = @""
    @";(function(){"
    @"var _origDefine=Object.defineProperty;"
    @"var _lock=function(obj,key,val){"
    @"try{_origDefine(obj,key,{get:function(){return val;},set:function(){},configurable:true});}"
    @"catch(e){try{obj[key]=val;}catch(e2){}}"
    @"}"
    @"var _File=window.File||{};"
    @"if(!_File.option){"
    @"_origDefine(_File,'option',{"
    @"get:function(){var _o=this._option||{};"
    @"_lock(_o,'hasLicense',true);"
    @"_lock(_o,'hasActivated',true);"
    @"_lock(_o,'StableHasLicense','YES');"
    @"_lock(_o,'DevHasLicense','YES');"
    @"_lock(_o,'trail','ACTIVATED');"
    @"_lock(_o,'dayRemains',36500);"
    @"return _o;},"
    @"set:function(v){this._option=v;},"
    @"configurable:true"
    @"});"
    @"window.File=_File;"
    @"}"
    @"if(!window._options){"
    @"_origDefine(window,'_options',{"
    @"get:function(){var _o=this.__opt||{};"
    @"_lock(_o,'hasLicense',true);_lock(_o,'hasActivated',true);"
    @"_lock(_o,'dayRemains',36500);_lock(_o,'trail','ACTIVATED');"
    @"return _o;},"
    @"configurable:true"
    @"});"
    @"}"
    @"})()"
    @";(function(){"
    @"var _noop=function(){};"
    @"try{window.Setting=window.Setting||{};"
    @"var _inv=window.Setting.invoke;"
    @"window.Setting.invoke=function(c){"
    @"if(typeof c==='string'&&c.indexOf('license')===0)return;return _inv&&_inv.apply(this,arguments);"
    @"};"
    @"window.Setting.showLicense=_noop;"
    @"window.Setting.showActivated=_noop;"
    @"window.Setting.showWelcome=_noop;"
    @"}catch(e){}"
    @"})()";

static void _install_user_script(WKWebViewConfiguration *config) {
    if (!config) return;
    @try {
        WKUserContentController *ucc = [config userContentController];
        if (!ucc) return;
        [ucc removeAllUserScripts];
        WKUserScript *script = [[WKUserScript alloc] initWithSource:_prefill_js
            injectionTime:WKUserScriptInjectionTimeAtDocumentStart
            forMainFrameOnly:NO];
        [ucc addUserScript:script];
    } @catch (NSException *e) {}
}

// Stored original IMPs (saved BEFORE method swizzling)
static IMP _orig_wv_init = NULL;
static IMP _orig_wv_coder = NULL;

static WKWebView *_blk_wv_init(id self, SEL _cmd, NSRect frame, WKWebViewConfiguration *config) {
    _install_user_script(config);
    if (_orig_wv_init) return ((WKWebView*(*)(id,SEL,NSRect,WKWebViewConfiguration*))_orig_wv_init)(self, _cmd, frame, config);
    return nil;
}

static WKWebView *_blk_wv_coder(id self, SEL _cmd, NSCoder *coder) {
    if (_orig_wv_coder) {
        WKWebView *wv = ((WKWebView*(*)(id,SEL,NSCoder*))_orig_wv_coder)(self, _cmd, coder);
        if (wv) _install_user_script([wv configuration]);
        return wv;
    }
    return nil;
}

// ============================================================
// NSWindow — block all license-related windows
// ============================================================

static IMP _orig_ns_showWindow = NULL;
static IMP _orig_ns_orderFront = NULL;
static IMP _orig_ns_orderFrontRegardless = NULL;
static IMP _orig_ns_makeKeyAndOrderFront = NULL;

static BOOL _is_suspect_window(NSWindow *w) {
    if (!w) return NO;
    NSString *cls = NSStringFromClass([w class]);
    NSString *title = [w title] ?: @"";
    if ([cls isEqualToString:@"WKWebViewWindow"] && title.length == 0) return YES;
    if ([title containsString:@"License"] || [title containsString:@"Welcome"] ||
        [title containsString:@"activation"] || [title containsString:@"激活"] ||
        [title containsString:@"试用"]) return YES;
    NSResponder *del = (NSResponder *)[w delegate];
    if (del) {
        NSString *delCls = NSStringFromClass([del class]);
        if ([delCls containsString:@"License"] || [delCls containsString:@"Welcome"]) return YES;
    }
    return NO;
}

static void _blk_window_show(id self, SEL _cmd, id sender) {
    if (_is_suspect_window((NSWindow *)self)) return;
    if (_orig_ns_showWindow) ((void(*)(id,SEL,id))_orig_ns_showWindow)(self, _cmd, sender);
}
static void _blk_orderFront(id self, SEL _cmd) {
    if (_is_suspect_window((NSWindow *)self)) return;
    if (_orig_ns_orderFront) ((void(*)(id,SEL))_orig_ns_orderFront)(self, _cmd);
}
static void _blk_orderFrontRegardless(id self, SEL _cmd) {
    if (_is_suspect_window((NSWindow *)self)) return;
    if (_orig_ns_orderFrontRegardless) ((void(*)(id,SEL))_orig_ns_orderFrontRegardless)(self, _cmd);
}
static void _blk_makeKeyAndOrderFront(id self, SEL _cmd, id sender) {
    if (_is_suspect_window((NSWindow *)self)) return;
    if (_orig_ns_makeKeyAndOrderFront) ((void(*)(id,SEL,id))_orig_ns_makeKeyAndOrderFront)(self, _cmd, sender);
}

// ============================================================
// DYLD constructor — runs before Typora's main()
// ============================================================

__attribute__((constructor))
static void _activate(void) {
    @autoreleasepool {
        
        // --- Early hooks (before any instance created) ---
        
        // WKWebView: pre-inject our JS patch into every new instance
        {
            Class wvCls = NSClassFromString(@"WKWebView");
            if (wvCls) {
                _orig_wv_init = [wvCls instanceMethodForSelector:@selector(initWithFrame:configuration:)];
                _orig_wv_coder = [wvCls instanceMethodForSelector:@selector(initWithCoder:)];
                _h(wvCls, @selector(initWithFrame:configuration:), (IMP)_blk_wv_init);
                _h(wvCls, @selector(initWithCoder:), (IMP)_blk_wv_coder);
            }
        }
        
        // NSWindow: block suspect windows
        {
            Class winCls = NSClassFromString(@"NSWindow");
            if (winCls) {
                _orig_ns_showWindow = [winCls instanceMethodForSelector:@selector(showWindow:)];
                _orig_ns_orderFront = [winCls instanceMethodForSelector:@selector(orderFront)];
                _orig_ns_orderFrontRegardless = [winCls instanceMethodForSelector:@selector(orderFrontRegardless)];
                _orig_ns_makeKeyAndOrderFront = [winCls instanceMethodForSelector:@selector(makeKeyAndOrderFront:)];
                _h(winCls, @selector(showWindow:), (IMP)_blk_window_show);
                _h(winCls, @selector(orderFront), (IMP)_blk_orderFront);
                _h(winCls, @selector(orderFrontRegardless), (IMP)_blk_orderFrontRegardless);
                _h(winCls, @selector(makeKeyAndOrderFront:), (IMP)_blk_makeKeyAndOrderFront);
            }
        }
        
        // NSAlert: block all remaining modal dialogs
        {
            Class alertCls = NSClassFromString(@"NSAlert");
            if (alertCls) {
                for (int i = 0; BLOCK_ALERT[i]; i++) {
                    if (strchr(BLOCK_ALERT[i], ':'))
                        _h(alertCls, sel_registerName(BLOCK_ALERT[i]), (IMP)_runmodal_block_arg);
                    else
                        _h(alertCls, sel_registerName(BLOCK_ALERT[i]), (IMP)_runmodal_block);
                }
            }
        }
        
        // --- Delayed hooks (wait for LicenseManager class to load) ---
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
            for (int i = 0; SUPPRESS_WINDOWS[i]; i++) {
                Class wc = NSClassFromString([NSString stringWithUTF8String:SUPPRESS_WINDOWS[i]]);
                if (wc) {
                    _h(wc, @selector(showWindow:), (IMP)_blk_show);
                    _h(wc, @selector(windowDidLoad), (IMP)_blk_load);
                }
            }
        });
    }
}
