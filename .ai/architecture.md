# Architecture & Reference — For AI That Wants To Modify/Extend

## System Overview

```
Typora.app process launch
        │
        ▼
dyld loads typora_enhancer.dylib via DYLD_INSERT_LIBRARIES
        │
        ▼
constructor: delay 500ms
  ├── hook LicenseManager class (12 instance methods)
  ├── hook LicenseWindowController (showWindow + windowDidLoad)
  └── hook WelcomeWindowController (showWindow)
        │
        ▼
constructor: delay 1500ms  
  └── dispatch_source_t timer, 1Hz
        └── enumerate NSWindows → find WKWebView → inject JS
```

## Hooked Methods (14 total)

LicenseManager (class):
| Original | Replacement |
|----------|-------------|
| `hasLicense` | returns YES |
| `shouldPreventLicensePanelShow` | returns YES |
| `showLicenseIfNeeded` | no-op |
| `showLicense:` | no-op |
| `showWelcome` | no-op |
| `showTrailEnd` | no-op |
| `validateDevTrailEnd` | no-op |
| `postNotification` | no-op |
| `unfillLicense` | no-op |
| `cannotContonueUse:` | returns NO |
| `dayRemains` | returns 36500 |
| `dayRemainsFrom:` | returns 36500 |

LicenseWindowController:
- `showWindow:` → no-op (prevents window creation)
- `windowDidLoad` → calls super, then sets window.alphaValue=0

WelcomeWindowController:
- `showWindow:` → no-op

## JS State Injection (Every 1s)

Injected into ALL WKWebViews in ALL NSWindows:
```javascript
try {
  if (window._options) {
    window._options.hasLicense = true;
    window._options.hasActivated = true;
    window._options.dayRemains = 36500;
  }
  if (window.File && window.File.option) {
    File.option.hasLicense = true;
  }
} catch(e) {}
```

## Static JS Patches (install.sh applies once)

**main.js** (`Typora.app/.../appsrc/main.js`):
```
BEFORE: File.option.hasLicense?"YES":"NO"
AFTER:  (true)?"YES":"NO"   ← sed replaces all occurrences
```

**LicenseIndex.js** (`Typora.app/.../page-dist/static/js/LicenseIndex.180dd4c7.js`):
```
BEFORE: O=a.a.useState(l),C=Object(f.a)(O,2),P=C[0]
AFTER:  P=true,O=a.a.useState(!0),C=Object(f.a)(O,2)

BEFORE: E=a.a.useState(p),x=Object(f.a)(E,2),T=x[0]  
AFTER:  T=0,E=a.a.useState(0),x=Object(f.a)(E,2)
```
- `P` = activation boolean (was derived from useState of ecp)
- `T` = stage number (0 = at-rest, 2 = offline activation flow)

## Class Names (from nm on Typora binary)

All swizzle targets are discovered via:
```bash
nm /Applications/Typora.app/Contents/MacOS/Typora | grep -E "LicenseManager|LicenseWindow|WelcomeWindow"
```

## macOS Quirks

| Issue | Cause | Fix |
|-------|-------|-----|
| Finder/Dock launch fails | LaunchServices strips DYLD_ env | Launch from terminal only |
| Codesign EXC_BAD_ACCESS | `--options runtime` flag | Omit runtime flag on ad-hoc sign |
| Null crash in hook_m | Some classes not loaded | `dispatch_after` + main queue delay |
| WKWebView evaluateJavaScript crash | Hook timing too early | Delayed 1500ms + autoreleasepool |
| Script runs but not in Finder | DYLD cleared by sandbox | Use wrapper script |

## Adding New Hooks

```objc
// 1. Add hook function
static void _new_hook(id s, SEL _c) { /* your logic */ }

// 2. Install inside existing dispatch_after block  
_h(targetClass, @selector(targetSelector), (IMP)_new_hook);

// 3. Test: run make && bash install.sh && ~/bin/typora
```
