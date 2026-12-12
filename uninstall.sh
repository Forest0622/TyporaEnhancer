#!/bin/bash
# TyporaEnhancer Universal Uninstaller

set -euo pipefail

TYPORA_APP="${1:-/Applications/Typora.app}"
ENHANCER_DIR="$HOME/Library/Application Support/TyporaEnhancer"

echo "=== TyporaEnhancer Uninstaller ==="
echo ""

# Remove dylib
echo "Removing dylib..."
rm -rf "$ENHANCER_DIR"
echo "  ✓ $ENHANCER_DIR deleted"

# Restore JS backups
echo "Restoring JS files..."
RESTORED=0
find "$TYPORA_APP" -name "*.bak_enhancer" 2>/dev/null | while read bak; do
    orig="${bak%.bak_enhancer}"
    mv "$bak" "$orig" && echo "  ✓ Restored $(basename "$orig")" && RESTORED=$((RESTORED+1))
done
if [ $RESTORED -eq 0 ]; then
    echo "  (no .bak_enhancer files found — nothing to restore)"
fi

# Remove wrapper
echo "Removing wrapper..."
rm -f "$HOME/bin/typora"
echo "  ✓ ~/bin/typora deleted"

# Remove quarantine (in case we added it)
xattr -d com.apple.quarantine "$TYPORA_APP" 2>/dev/null || true

echo ""
echo "=== Done. ==="
echo "  Next: restore original codesign if needed,"
echo "  then relaunch Typora."
