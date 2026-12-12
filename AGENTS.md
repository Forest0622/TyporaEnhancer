# AGENTS.md — For AI Coding Assistants

## What This Project Does

macOS runtime enhancement via DYLD injection + ObjC swizzling + WKWebView JS injection.

## One-Shot Setup (run these exact commands)

```bash
# 1. Build dylib
make clean && make

# 2. Install (patches JS, creates launcher, re-signs)
bash install.sh

# 3. Launch (MUST use wrapper — macOS strips DYLD_INSERT_LIBRARIES otherwise)
~/bin/typora

# 4. Verify
#    — No trial popup on startup
#    — Typora menu → 我的许可证 → shows 已激活
```

## If Typora Already Installed Elsewhere

```bash
bash install.sh /path/to/other/Typora.app
```

## Uninstall

```bash
bash uninstall.sh
```

## Files

| File | What |
|------|------|
| `src/hook.m` | dylib — configure target class + method arrays at top |
| `Makefile` | `make` to build `dist/hook.dylib` |
| `install.sh` | Compile → install dylib → patch 2 JS files → create launcher → re-sign |
| `uninstall.sh` | Remove everything, restore JS backups, restore codesign |

## Key Facts to Know

- **macOS LaunchServices strips DYLD_INSERT_LIBRARIES** — must launch via `~/bin/typora` wrapper, NOT Finder/Dock
- **JS patch is cosmetics only** — ObjC hook alone unlocks all functionality
- **JS patch targets** (install.sh handles this automatically):
  - `main.js`: `File.option.hasLicense` → `(true)`
  - `LicenseIndex.*.js`: `useState` state vars → hardcoded activated values
- **Codesign**: ad-hoc, NO runtime flag (runtime clears DYLD_INSERT_LIBRARIES)
- **Survives updates**: ObjC layer 99% survives (LicenseManager class name stable), JS patch may need re-run
