# Quick Start — Drop This To Any AI

> Paste the block below into any AI coding assistant. It will build, install, and verify TyporaEnhancer automatically.

```
You are setting up TyporaEnhancer — a macOS runtime enhancement framework for Typora.

## Project Location
$PROJECT_ROOT = directory containing this .ai/ folder

## Your Tasks (in order)

1. **Build the dylib**
   ```bash
   cd $PROJECT_ROOT && make
   ```
   This produces `dist/typora_enhancer.dylib` (51KB arm64 Mach-O).

2. **Install everything**
   ```bash
   cd $PROJECT_ROOT && bash install.sh
   ```
   This:
   - Copies dylib to ~/Library/Application Support/TyporaEnhancer/
   - Re-signs Typora.app with ad-hoc identity (removes hardened runtime)
   - Patches Typora's JS files (main.js + LicenseIndex.js)
   - Creates ~/bin/typora launcher wrapper

3. **Verify the install**
   ```bash
   # Check dylib exists
   ls -la "$HOME/Library/Application Support/TyporaEnhancer/typora_enhancer.dylib"
   
   # Check wrapper exists and is executable
   ls -la "$HOME/bin/typora"
   
   # Check JS patches applied
   grep -c '\(true\)' /Applications/Typora.app/Contents/Resources/TypeMark/appsrc/main.js
   grep -c 'P=true' /Applications/Typora.app/Contents/Resources/TypeMark/page-dist/static/js/LicenseIndex*.js
   ```

4. **Launch Typora with enhancement**
   ```bash
   # Kill any existing Typora
   pkill -f Typora; sleep 1
   
   # Launch with dylib injection, capture log
   bash ~/bin/typora > /tmp/typora_run.log 2>&1 &
   
   # Wait for startup
   sleep 8
   
   # Verify it's running
   pgrep -fa Typora
   
   # Show log (should have no crash, no deprecation warnings beyond standard WKWebView ones)
   cat /tmp/typora_run.log
   ```

5. **Tell the user what to verify**
   - Open Typora → should be NO trial popup
   - Click menu "Typora" → "我的许可证" → should show "已激活" / "Typora Activated"
   - Typora must be launched via `~/bin/typora` or terminal DYLD_INSERT_LIBRARIES command (Finder/Dock launch strips DYLD env vars)

## Troubleshooting

If Typora crashes on launch:
- `bash uninstall.sh && make clean && make && bash install.sh`
- Check macOS version (tested on arm64 Apple Silicon)
- Check if SIP is fully enabled; try `csrutil status`

If license page still shows "未激活":
- Check JS patches: grep 'P=true' LicenseIndex*.js
- Check ObjC hooks are loaded: strings on dylib should show V12 markers
- The hook uses periodic WKWebView injection — give it 2-3 seconds after window opens

## Technical Notes for AI

- The dylib uses `__attribute__((constructor))` — no explicit load call needed
- All runtime hooks are DISPATCH_DELAYED (500ms, main queue) to avoid null-class crashes
- `DYLD_INSERT_LIBRARIES` is cleared by LaunchServices — terminal launch only
- Codesign uses ad-hoc, no `--options runtime` (that flag blocks DYLD injection)
- 12 LicenseManager methods swizzled + 2 window controllers suppressed + 1Hz JS injection
```
