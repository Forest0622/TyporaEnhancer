# Troubleshooting — For AI Diagnostics

## Scenario 1: Typora crashes immediately (PID dies right after launch)

AI diagnosis checklist:
```bash
# 1. Check crash log
LATEST=$(ls -t ~/Library/Logs/DiagnosticReports/Typora*.ips 2>/dev/null | head -1)
grep -E "exception|faulting|EXC_BAD|SIGSEGV|LicenseHook|typora_enhancer" "$LATEST" | head -20

# 2. Check dylib is valid
otool -L ~/Library/Application\ Support/TyporaEnhancer/typora_enhancer.dylib
file ~/Library/Application\ Support/TyporaEnhancer/typora_enhancer.dylib

# 3. Try without dylib
/Applications/Typora.app/Contents/MacOS/Typora
# If this works, issue is in our hook code — likely a method_setImplementation
# on a class that doesn't respond to that selector
```

## Scenario 2: Launch succeeds, but trial popup still appears

AI diagnosis:
```bash
# Check hook loaded (dyld actually loaded our dylib)
# Search for our constructor markers in the running process
# If the dylib wasn't loaded → DYLD_INSERT_LIBRARIES was stripped

# Is the user launching from Finder/Dock? Must use terminal or wrapper
echo "Launched from terminal? $(pgrep -fa Typora | grep -c /bin/zsh)"

# Verify 12 LicenseManager methods are swizzled
nm -f objc /Applications/Typora.app/Contents/MacOS/Typora | grep LicenseManager

# Run with verbose logging (recompile dylib with NSLog in constructor)
# Current version has no logs — re-enable for debugging
```

## Scenario 3: License page shows "未激活" but no popup

AI diagnosis:
```bash
# This means ObjC hooks WORK but JS patches didn't apply
# The component reads props from window._options (JSBridge call)
# AND from LicenseIndex.js useState chain

# Check static JS patches
grep -c 'P=true' /Applications/Typora.app/.../LicenseIndex*.js
grep -c '\(true\)' /Applications/Typora.app/.../main.js

# Check dylib is injecting JS (should be every 1s)
# Recompile with NSLog in _inject() to confirm

# If dylib injects but page still wrong → component re-renders overwrite
# → Add more aggressive injection (higher frequency, or hook JSBridge response)
```

## Scenario 4: "You can't open Typora because the developer cannot be verified"

AI fix:
```bash
xattr -d com.apple.quarantine /Applications/Typora.app
codesign --force --deep --sign - /Applications/Typora.app
```

## Scenario 5: SIP-related

```bash
# Check SIP status
csrutil status

# The runtime flag stripping is important — verify codesign flags
codesign -dv /Applications/Typora.app 2>&1 | grep flags
# Should NOT contain "runtime"
```

## Generic AI Debug Process

1. Always start with `make clean && make && bash install.sh` before deep debugging
2. Check macOS crash report: `~/Library/Logs/DiagnosticReports/Typora*.ips`
3. Verify dylib is being loaded: `DYLD_PRINT_LIBRARIES=1 bash ~/bin/typora` (lots of output, grep for typora_enhancer)
4. Check JS patches directly in Typora.app bundle
5. The fix most often needed: add more `dispatch_after` delay before hook installation
