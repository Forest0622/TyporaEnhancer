#!/bin/bash
# TyporaEnhancer — Version Analyzer
# 扫描任意版本 Typora，自动检测类名、方法、JS 文件
# 用法: bash scripts/analyze.sh [/path/to/Typora.app]

set -uo pipefail

TYPORA_APP="${1:-/Applications/Typora.app}"
BIN="$TYPORA_APP/Contents/MacOS/Typora"

echo "=========================================="
echo " TyporaEnhancer — Version Analyzer"
echo "=========================================="
echo ""

if [ ! -f "$BIN" ]; then
    echo "✗ Typora binary not found at $BIN"
    exit 1
fi

# ---------- 版本 ----------
echo "📦 Version Info"
echo "----------------------------------------------------------"
VER=$(defaults read "$TYPORA_APP/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "unknown")
BUILD=$(defaults read "$TYPORA_APP/Contents/Info.plist" CFBundleVersion 2>/dev/null || echo "unknown")
ARCH=$(file -b "$BIN")
echo "  Version:  $VER ($BUILD)"
echo "  Binary:   $ARCH"

# universal binary slice
if echo "$ARCH" | grep -q "Mach-O universal"; then
    echo "  Slices:"
    lipo -info "$BIN" 2>/dev/null | sed 's/^/    /' || true
fi
echo ""

# ---------- ObjC 类 ----------
echo "🔍 ObjC Classes (License/Trial/Welcome related)"
echo "----------------------------------------------------------"
nm -f objc "$BIN" 2>/dev/null | grep -E "^@interface" | grep -Ei "License|Trail|Trial|Welcome|Activation|Register" || echo "  (nm yielded nothing — trying strings)"
echo ""

# ---------- 方法 ----------
echo "🔧 LicenseManager Instance Methods"
echo "----------------------------------------------------------"
nm -f objc "$BIN" 2>/dev/null | grep -A 30 "@interface LicenseManager" | grep "^[-+]" || echo "  (not found via nm)"
echo ""

# ---------- 关键字符串 ----------
echo "📋 Key Strings (for method name verification)"
echo "----------------------------------------------------------"
strings "$BIN" | grep -E "^(hasLicense|dayRemains|showLicense|unfillLicense|cannotContonue|showTrailEnd|postNotification|validateDevTrailEnd|showWelcome|LicenseManager|LicenseWindowController|WelcomeWindowController|shouldPreventLicensePanelShow)$" | sort
echo ""

# ---------- JS 文件 ----------
echo "📄 JS Chunks in bundle"
echo "----------------------------------------------------------"
find "$TYPORA_APP" -name "*.js" -not -path "*/node_modules/*" -not -name "*.bak*" | sort
echo ""

# ---------- LicenseIndex 分析 ----------
echo "🎯 LicenseIndex useState Chain Analysis"
echo "----------------------------------------------------------"
LICENSE_JS=$(find "$TYPORA_APP" -name "LicenseIndex.*.js" -not -name "*.bak*" | head -1)
if [ -n "$LICENSE_JS" ]; then
    echo "File: $(basename "$LICENSE_JS")"
    echo ""
    echo "useState calls:"
    grep -oE 'useState\([^)]*\)' "$LICENSE_JS" | head -10 | sed 's/^/  /'
    echo ""
    echo "P assignment (license activated flag):"
    grep -oE ',P=[A-Za-z]\[0\]' "$LICENSE_JS" | head -3 | sed 's/^/  /'
    echo ""
    echo "T assignment (license stage number):"
    grep -oE ',T=[A-Za-z]\[0\]' "$LICENSE_JS" | head -3 | sed 's/^/  /'
    echo ""
    echo "hasLicense references:"
    grep -oE '\.hasLicense[^,;)]*' "$LICENSE_JS" | sort -u | head -10 | sed 's/^/  /'
else
    echo "  LicenseIndex.js not found!"
fi
echo ""

# ---------- main.js 分析 ----------
echo "🎯 main.js hasLicense References"
echo "----------------------------------------------------------"
MAIN_JS=$(find "$TYPORA_APP" -path "*/appsrc/main.js" | head -1)
if [ -n "$MAIN_JS" ]; then
    grep -n "hasLicense" "$MAIN_JS" | head -10 | sed 's/^/  /'
else
    echo "  main.js not found (may be bundled differently)"
fi
echo ""

# ---------- 签名状态 ----------
echo "🔐 Codesign Status"
echo "----------------------------------------------------------"
codesign -dv "$TYPORA_APP" 2>&1 | grep -E "Identifier|Version|TeamIdentifier|flags" | sed 's/^/  /'
echo ""

echo "=========================================="
echo " Done. Report saved to /tmp/typora_analyze.txt"
echo "=========================================="

# 保存报告
{
    echo "Typora $VER ($BUILD) — $ARCH"
    echo "Date: $(date)"
    echo ""
    echo "=== Classes ==="
    nm -f objc "$BIN" 2>/dev/null | grep -E "^@interface" | grep -Ei "License|Trail|Trial|Welcome|Activation"
    echo ""
    echo "=== LicenseManager Methods ==="
    nm -f objc "$BIN" 2>/dev/null | grep -A 30 "@interface LicenseManager" | grep "^[-+]"
    echo ""
    echo "=== Key Strings ==="
    strings "$BIN" | grep -E "^(hasLicense|dayRemains|showLicense|unfillLicense|cannotContonue|showTrailEnd|postNotification|LicenseManager|LicenseWindowController|WelcomeWindowController|shouldPreventLicensePanelShow)$" | sort
    echo ""
    echo "=== JS Files ==="
    find "$TYPORA_APP" -name "*.js" -not -path "*/node_modules/*" -not -name "*.bak*" | sort
} > /tmp/typora_analyze.txt
