#!/bin/bash
# TyporaEnhancer Uninstaller

set -euo pipefail

ENHANCER_DIR="$HOME/Library/Application Support/TyporaEnhancer"
TYPORA_APP="/Applications/Typora.app"

echo "=== TyporaEnhancer Uninstaller ==="

# Remove dylib
echo "Removing dylib..."
rm -rf "$ENHANCER_DIR"

# Restore JS backups
echo "Restoring JS files..."
find "$TYPORA_APP" -name "*.bak_enhancer" | while read bak; do
    orig="${bak%.bak_enhancer}"
    mv "$bak" "$orig" 2>/dev/null && echo "  Restored $(basename "$orig")"
done

# Remove wrapper
echo "Removing wrapper..."
rm -f "$HOME/bin/typora"

echo ""
echo "=== Done. You may want to restart Typora ==="
