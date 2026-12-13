#!/bin/bash
# TyporaEnhancer Universal Installer
# 自适应版：自动探测新版本的 JS 文件名 + useState 模式
# 用法: bash install.sh [/path/to/Typora.app]

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")" && pwd)"
ENHANCER_DIR="$HOME/Library/Application Support/TyporaEnhancer"
DYLIB_SRC="$PROJECT_ROOT/dist/hook.dylib"
TYPORA_APP="${1:-/Applications/Typora.app}"
TYPORA_BIN="$TYPORA_APP/Contents/MacOS/Typora"

echo "=========================================="
echo " TyporaEnhancer Installer (Universal)"
echo "=========================================="
echo ""

# ---------- Prerequisites ----------
if [ ! -f "$DYLIB_SRC" ]; then
    echo "✗ dist/hook.dylib not found"
    echo "  Run 'make' first, or copy your dylib here"
    exit 1
fi
if [ ! -f "$TYPORA_BIN" ]; then
    echo "✗ Typora not found at $TYPORA_APP"
    exit 1
fi

VER=$(defaults read "$TYPORA_APP/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "unknown")
echo "📦 Target: Typora $VER"
echo ""

# ---------- 1. Install dylib ----------
echo "[1/5] Installing dylib..."
mkdir -p "$ENHANCER_DIR"
cp "$DYLIB_SRC" "$ENHANCER_DIR/hook.dylib"
codesign --force --sign - "$ENHANCER_DIR/hook.dylib" 2>/dev/null || true
echo "  ✓ $ENHANCER_DIR/hook.dylib"
echo ""

# ---------- 2. Re-sign (strip runtime flag) ----------
echo "[2/5] Re-signing Typora (ad-hoc, no runtime flag)..."
codesign --force --deep --sign - "$TYPORA_APP" 2>/dev/null || true
xattr -d com.apple.quarantine "$TYPORA_APP" 2>/dev/null || true
echo "  ✓ Re-signed without hardened runtime"
echo ""

# ---------- 3. Patch frame.js (critical — controls all license state) ----------
echo "[3/6] Patching frame.js..."
FRAME_JS=$(find "$TYPORA_APP" -path "*/appsrc/window/frame.js" | head -1)
if [ -n "$FRAME_JS" ] && [ -f "$FRAME_JS" ]; then
    if ! grep -q '.bak_enhancer' "$FRAME_JS" 2>/dev/null; then
        cp "$FRAME_JS" "${FRAME_JS}.bak_enhancer"
    fi
    BEFORE=$(grep -c 'File\.option\.hasLicense' "$FRAME_JS" 2>/dev/null || echo 0)
    sed -i '' 's/File\.option\.hasLicense/(true)/g' "$FRAME_JS"
    echo "  ✓ frame.js patched ($BEFORE occurrences)"
else
    echo "  ⚠ frame.js not found"
fi
echo ""

# ---------- 4. Patch main.js ----------
echo "[4/6] Patching main.js..."
MAIN_JS=$(find "$TYPORA_APP" -path "*/appsrc/main.js" | head -1)
if [ -n "$MAIN_JS" ] && [ -f "$MAIN_JS" ]; then
    if ! grep -q '.bak_enhancer' "$MAIN_JS" 2>/dev/null; then
        cp "$MAIN_JS" "${MAIN_JS}.bak_enhancer"
    fi
    BEFORE=$(grep -c 'File\.option\.hasLicense' "$MAIN_JS" 2>/dev/null || echo 0)
    sed -i '' 's/File\.option\.hasLicense/(true)/g' "$MAIN_JS"
    echo "  ✓ main.js patched ($BEFORE occurrences)"
else
    echo "  ⚠ main.js not found — skipping"
fi
echo ""

# ---------- 5. Patch LicenseIndex.js (adaptive) ----------
echo "[5/6] Patching LicenseIndex.js (auto-detect)..."
LICENSE_JS=$(find "$TYPORA_APP" -name "LicenseIndex.*.js" -not -name "*.bak*" | head -1)

if [ -n "$LICENSE_JS" ] && [ -f "$LICENSE_JS" ]; then
    echo "  Found: $(basename "$LICENSE_JS")"
    
    # Backup
    if [ ! -f "${LICENSE_JS}.bak_enhancer" ]; then
        cp "$LICENSE_JS" "${LICENSE_JS}.bak_enhancer"
    fi
    
    # Strategy A: Try standard v1.14.18 pattern
    if grep -q 'Object(f\.a)' "$LICENSE_JS" && grep -q ',P=[A-Za-z]\[0\]' "$LICENSE_JS"; then
        echo "  Pattern: v1.14.18-style useState chain detected"
        
        # Patch P (activation flag)
        sed -i '' -E 's/([A-Za-z])=([A-Za-z])\.[A-Za-z]\.useState\([^)]*\),([A-Za-z])=Object\([A-Za-z]\.[A-Za-z]\)\([A-Za-z],2\),P=\3\[0\]/P=true,\1=\2.a.useState(!0),\3=Object(f.a)(\1,2)/' "$LICENSE_JS"
        
        # Patch T (stage number)
        sed -i '' -E 's/([A-Za-z])=([A-Za-z])\.[A-Za-z]\.useState\([^)]*\),([A-Za-z])=Object\([A-Za-z]\.[A-Za-z]\)\([A-Za-z],2\),T=\3\[0\]/T=0,\1=\2.a.useState(0),\3=Object(f.a)(\1,2)/' "$LICENSE_JS"
        
        echo "  ✓ P=true, T=0 injected"
    else
        # Strategy B: Generic — try any useState P/T pattern
        echo "  Pattern: non-standard — trying generic match..."
        
        # Find P definition line
        P_PATTERN=$(grep -nE ',P=[A-Za-z]\[0\]' "$LICENSE_JS" | head -1)
        if [ -n "$P_PATTERN" ]; then
            P_LINE=$(echo "$P_PATTERN" | cut -d: -f1)
            sed -i '' "${P_LINE}s/P=[A-Za-z]\[0\]/P=true/" "$LICENSE_JS"
            echo "  ✓ P=true (line $P_LINE)"
        fi
        
        T_PATTERN=$(grep -nE ',T=[A-Za-z]\[0\]' "$LICENSE_JS" | head -1)
        if [ -n "$T_PATTERN" ]; then
            T_LINE=$(echo "$T_PATTERN" | cut -d: -f1)
            sed -i '' "${T_LINE}s/T=[A-Za-z]\[0\]/T=0/" "$LICENSE_JS"
            echo "  ✓ T=0 (line $T_LINE)"
        fi
        
        if [ -z "$P_PATTERN" ] && [ -z "$T_PATTERN" ]; then
            echo "  ⚠ Could not auto-detect P/T — ObjC hook + JS injection still covers functionality"
        fi
    fi
else
    echo "  ⚠ LicenseIndex.js not found — ObjC hook + JS injection covers functionality"
fi
echo ""

# ---------- 5. Create launcher wrapper ----------
echo "[6/6] Creating launcher wrapper..."
mkdir -p "$HOME/bin"
cat > "$HOME/bin/typora" << WRAPPER_EOF
#!/bin/bash
# Typora launcher with enhancer dylib
# ⚠ Must use terminal launch — Finder/Dock strips DYLD_INSERT_LIBRARIES
export DYLD_INSERT_LIBRARIES="$ENHANCER_DIR/hook.dylib"
exec "$TYPORA_BIN" "\$@"
WRAPPER_EOF
chmod +x "$HOME/bin/typora"
echo "  ✓ ~/bin/typora (DYLD_INSERT_LIBRARIES=$ENHANCER_DIR/hook.dylib)"
echo ""

# ---------- Summary ----------
echo "=========================================="
echo " Install Complete!"
echo "=========================================="
echo ""
echo " Verify:"
echo "   ~/bin/typora              # launch with enhancer"
echo "   (no trial popup)"
echo "   → Typora menu → 我的许可证 → should say 已激活"
echo ""
echo " Uninstall:"
echo "   bash uninstall.sh"
echo ""
