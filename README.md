# RuntimeHook — macOS Runtime Enhancement Framework

> Demo of DYLD_INSERT_LIBRARIES + ObjC Runtime Swizzling + WKWebView JavaScript Injection.

---

## 🤖 AI Coding Assistants — DO THIS NOW (zero prompt)

```bash
# 1. Build
make

# 2. Install (auto-detects Typora.app, patches JS, creates launcher)
bash install.sh

# 3. Launch (must use wrapper — macOS LaunchServices strips DYLD_INSERT_LIBRARIES)
~/bin/typora

# 4. Verify
#    — No trial popup on startup
#    — Typora menu → 我的许可证 → says 已激活
```

That's it. Read the rest only if something breaks or Typora updated.

---

## What This Does

Three-layer enhancement, no binary patching:

```
┌─────────────────────────────────────────────────┐
│ Layer 1: ObjC Runtime Hook (DYLD_INSERT_LIBRARIES)
│   LicenseManager:
│     hasLicense → YES
│     dayRemains → 36500
│     cannotContonueUse: → NO
│     showLicenseIfNeeded/showWelcome → no-op
│   LicenseWindowController/WelcomeWindowController:
│     showWindow: → BLOCKED
│     windowDidLoad → alpha=0
├─────────────────────────────────────────────────┤
│ Layer 2: WKWebView Periodic JS Injection (every 1s)
│   window._options.hasLicense = true
│   File.option.hasLicense = true
├─────────────────────────────────────────────────┤
│ Layer 3: Static JS Patch (install.sh does this once)
│   main.js:           File.option.hasLicense → (true)
│   LicenseIndex.js:   useState state → P=true, T=0
└─────────────────────────────────────────────────┘
```

## Files

| File | Purpose |
|------|---------|
| `src/hook.m` | dylib source — configure TARGET_CLASS + method arrays at top |
| `Makefile` | `make` / `make clean` |
| `install.sh` | Compile → install dylib → patch JS → create launcher → re-sign |
| `uninstall.sh` | Remove dylib, restore JS backups, restore codesign |
| `LICENSE` | MIT |

## Architecture

### Hook Source (`src/hook.m`)

Configurable — edit the arrays at the top for any ObjC app:

```objc
static const char *TARGET_CLASS = "LicenseManager";

static const char *RETURN_YES[]  = { "hasLicense", NULL };
static const char *RETURN_NO[]   = { "cannotContonueUse:", NULL };
static const char *RETURN_INT[]  = { "dayRemains", NULL };
static const char *NOP_METHODS[] = { "showLicenseIfNeeded", NULL };

static const char *SUPPRESS_WINDOWS[] = { "LicenseWindowController", NULL };
```

Uses `NSClassFromString` + `@selector` — zero hardcoded offsets, works across app versions.

### Why DYLD_INSERT_LIBRARIES?

macOS Gatekeeper + SIP make binary patching fragile. DYLD injection:
- ✅ No binary modification
- ✅ Works with codesign (ad-hoc, no runtime flag)
- ✅ Survives app updates (unless Apple changes the class name — extremely rare for ObjC core classes)

### Why the JS patch?

ObjC hook alone switches all functionality and blocks the popup. The JS patch makes "我的许可证" UI show "已激活" instead of "未激活". Pure cosmetics — ObjC layer is sufficient.

## Version Adaptation (when Typora updates)

```bash
# 1. Scan new binary for License-related classes/methods
nm -f objc /Applications/Typora.app/Contents/MacOS/Typora 2>/dev/null | grep -Ei "License|Trial|Welcome|Activation"

# 2. If LicenseManager class still exists → just re-run install.sh
bash install.sh

# 3. If class/method names changed → edit src/hook.m top arrays, then re-make
```

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| Crashing on launch | Wrong arch (should be arm64) | `make clean && make` |
| Popup still appears | Not using `~/bin/typora` wrapper | macOS LaunchServices strips DYLD_INSERT_LIBRARIES |
| "我的许可证" shows 未激活 | LicenseIndex.js hash changed | `bash install.sh` re-patches |
| macOS Gatekeeper warning | Codesign broken | `codesign --force --deep --sign - /Applications/Typora.app` |
| App Store update overwrites patches | Normal behavior | Re-run `bash install.sh` after update |

## License

MIT — see LICENSE file.

> This is a technical demonstration of macOS runtime manipulation techniques. Use responsibly and in compliance with software licensing terms.
