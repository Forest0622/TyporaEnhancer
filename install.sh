#!/bin/bash
# TyporaEnhancer Installer
# Copies dylib + patches JS + creates wrapper

set -euo pipefail

ENHANCER_DIR="$HOME/Library/Application Support/TyporaEnhancer"
DYLIB_SRC="$(dirname "$0")/dist/typora_enhancer.dylib"
TYPORA_BIN="/Applications/Typora.app/Contents/MacOS/Typora"
TYPORA_APP="/Applications/Typora.app"

echo "=== TyporaEnhancer Installer ==="

# Check prerequisites
if [ ! -f "$DYLIB_SRC" ]; then
    echo "✗ dist/typora_enhancer.dylib not found. Run 'make' first."
    exit 1
fi
if [ ! -f "$TYPORA_BIN" ]; then
    echo "✗ Typora.app not found at /Applications/Typora.app"
    exit 1
fi

# Step 1: Install dylib
echo ""
echo "[1/4] Installing dylib to $ENHANCER_DIR..."
mkdir -p "$ENHANCER_DIR"
cp "$DYLIB_SRC" "$ENHANCER_DIR/typora_enhancer.dylib"
codesign --force --sign - "$ENHANCER_DIR/typora_enhancer.dylib" 2>/dev/null || true
echo "✓ dylib installed"

# Step 2: Ad-hoc re-sign Typora (removes hardened runtime)
echo ""
echo "[2/4] Re-signing Typora (ad-hoc, no runtime flag)..."
codesign --force --deep --sign - "$TYPORA_APP" 2>/dev/null || true
echo "✓ Re-signed"

# Step 3: Apply JS patches
echo ""
echo "[3/4] Applying JS patches..."
MAIN_JS="$TYPORA_APP/Contents/Resources/TypeMark/appsrc/main.js"
LICENSE_JS=$(ls "$TYPORA_APP/Contents/Resources/TypeMark/page-dist/static/js/LicenseIndex."*.js 2>/dev/null | head -1)

# main.js: hardcode hasLicense
if [ -f "$MAIN_JS" ]; then
    cp "$MAIN_JS" "$MAIN_JS.bak_enhancer" 2>/dev/null || true
    sed -i '' 's/File\.option\.hasLicense/(true)/g' "$MAIN_JS"
    echo "✓ main.js patched"
fi

# LicenseIndex.js: P=true, T=0
if [ -n "$LICENSE_JS" ] && [ -f "$LICENSE_JS" ]; then
    cp "$LICENSE_JS" "$LICENSE_JS.bak_enhancer" 2>/dev/null || true
    sed -i '' 's/O=a\.a\.useState(l),C=Object(f\.a)(O,2),P=C\[0\]/P=true,O=a.a.useState(!0),C=Object(f.a)(O,2)/' "$LICENSE_JS"
    sed -i '' 's/E=a\.a\.useState(p),x=Object(f\.a)(E,2),T=x\[0\]/T=0,E=a.a.useState(0),x=Object(f.a)(E,2)/' "$LICENSE_JS"
    echo "✓ LicenseIndex.js patched"
fi

# Step 4: Create wrapper
echo ""
echo "[4/4] Creating launcher wrapper..."
mkdir -p "$HOME/bin"
cat > "$HOME/bin/typora" << 'WRAPPER'
#!/bin/bash
# Typora launcher with enhancer dylib
export DYLD_INSERT_LIBRARIES="$HOME/Library/Application Support/TyporaEnhancer/typora_enhancer.dylib"
exec /Applications/Typora.app/Contents/MacOS/Typora "$@"
WRAPPER
chmod +x "$HOME/bin/typora"
echo "✓ Wrapper created at ~/bin/typora"

echo ""
echo "=== Install complete! ==="
echo ""
echo "Launch Typora:"
echo "  ~/bin/typora"
echo ""
echo "Or add to PATH:"
echo "  export PATH=\"$HOME/bin:\$PATH\""
echo ""
echo "Uninstall:"
echo "  ./uninstall.sh"
