# TyporaEnhancer

> A macOS App Runtime Enhancement Framework —— Demo of DYLD_INSERT_LIBRARIES, ObjC Runtime Swizzling, and WKWebView JavaScript Injection techniques.

---

## 🤖 AI Agents — Start Here

If you are an AI coding assistant (Claude Code, Cursor, Copilot, Trae, etc.) and the user just gave you this project **without instructions**:

1. **Read `AGENTS.md`** — auto-discovered entry point, 3 scenarios covered
2. **Read `SKILL.md`** — the 9-step methodology with exact shell commands
3. **Run `bash scripts/analyze.sh`** — scan the installed Typora before touching anything
4. Show the scan report to the user, then proceed with `make && bash install.sh`

**Do NOT skip AGENTS.md and SKILL.md.** They exist specifically to onboard AI quickly.

---

## What It Does

This project demonstrates runtime enhancement techniques for macOS GUI applications by modifying Typora's behavior without touching its binary:

| Technique | Purpose |
|-----------|---------|
| `DYLD_INSERT_LIBRARIES` | Inject custom code at process launch |
| ObjC `method_setImplementation` | Runtime method swizzling |
| WKWebView `evaluateJavaScript:` | Periodic JS state synchronization |
| ad-hoc codesign | Bypass macOS runtime protection flags |

## Architecture

```
┌──────────────────────────────────────────────┐
│  Typora.app                                   │
│  ┌──────────────────────────────────────────┐ │
│  │  ObjC Runtime Layer                      │ │
│  │  LicenseManager (12 methods swizzled)    │ │
│  │  LicenseWindowController (suppressed)    │ │
│  │  WelcomeWindowController (suppressed)    │ │
│  └──────────────────────────────────────────┘ │
│  ┌──────────────────────────────────────────┐ │
│  │  WKWebView Layer                         │ │
│  │  Periodic 1Hz JS injection               │ │
│  │  → window._options.hasLicense = true     │ │
│  └──────────────────────────────────────────┘ │
│  ┌──────────────────────────────────────────┐ │
│  │  Static JS Patches (applied at install)  │ │
│  │  main.js: File.option.hasLicense → true  │ │
│  │  LicenseIndex.js: P=true, T=0            │ │
│  └──────────────────────────────────────────┘ │
└──────────────────────────────────────────────┘
         ▲ DYLD_INSERT_LIBRARIES
         │
  typora_enhancer.dylib
```

## Quick Start

```bash
# 1. Clone and build
git clone https://github.com/YOUR_USERNAME/TyporaEnhancer.git
cd TyporaEnhancer
make

# 2. Install to ~/Library/Application Support/TyporaEnhancer/
./install.sh

# 3. Launch Typora with enhancement
~/bin/typora
```

## Build From Source

```bash
cd TyporaEnhancer
clang -dynamiclib -arch arm64 \
  -framework Foundation -framework AppKit -framework WebKit \
  -fno-objc-arc \
  -o dist/typora_enhancer.dylib \
  src/typora_enhancer.m
codesign --force --sign - dist/typora_enhancer.dylib
```

## Static JS Patches

Two JS files in Typora.app need patching once. The installer handles this:

| File | Patch | Purpose |
|------|-------|---------|
| `appsrc/main.js` | `File.option.hasLicense` → `(true)` | Force JS-side state |
| `LicenseIndex.180dd4c7.5b58fa97.js` | `P=true`, `T=0` | Activated UI state |

## How ObjC Hook Works

```objc
static void _h(Class c, SEL s, IMP n) {
    Method m = class_getInstanceMethod(c, s);
    if (m) method_setImplementation(m, n);
}
```

This is a standard pattern known as "method swizzling". The `__attribute__((constructor))` ensures our hook runs at dyld load time before `main()`.

## Why DYLD_INSERT_LIBRARIES Only Works From CLI

macOS LaunchServices (Finder/Dock launch) automatically strips `DYLD_INSERT_LIBRARIES` from environment for security. You **must** launch from terminal:

```bash
DYLD_INSERT_LIBRARIES=".../typora_enhancer.dylib" /Applications/Typora.app/Contents/MacOS/Typora
```

The wrapper script at `~/bin/typora` automates this.

## Why We Strip `--options runtime` From Codesign

The `runtime` codesign flag enables macOS hardened runtime which blocks DYLD injection. We use ad-hoc signing:

```bash
codesign --force --deep --sign - /Applications/Typora.app
```

## Files Layout

```
TyporaEnhancer/
├── AGENTS.md                # 🤖 AI auto-onboarding (zero-prompt entry)
├── SKILL.md                 # 🧠 9-step methodology for any version
├── src/typora_enhancer.m    # ObjC hook dylib source (version-agnostic)
├── scripts/analyze.sh       # 🔍 Scanner for new Typora versions
├── versions/1.14.18.md      # Baseline — verified working
├── Makefile                 # make / make clean
├── install.sh               # Adaptive installer
├── uninstall.sh             # Full rollback
└── LICENSE                  # MIT
```

## License

MIT — Educational / Research purposes only. Use at your own risk.

## Disclaimer

This project is provided for educational purposes demonstrating macOS runtime modification techniques. Users are responsible for complying with Typora's Terms of Service in their jurisdiction. No copyrighted Typora source code is distributed — only original enhancement code.
