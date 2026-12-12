# TyporaEnhancer — SKILL

> 给 AI 用的方法论：拿到任意版本 Typora，按这套流程自己分析、自己生成 patch、自己激活。

---

## 0. 输入

- Typora.app 路径（默认 `/Applications/Typora.app`）
- macOS 架构（arm64 / x86_64）
- Typora 版本号（可选，自动探测）

---

## 1. 版本探测

```bash
# 拿版本号
defaults read /Applications/Typora.app/Contents/Info.plist CFBundleShortVersionString
defaults read /Applications/Typora.app/Contents/Info.plist CFBundleVersion

# 拿架构
file /Applications/Typora.app/Contents/MacOS/Typora

# 二进制 slice 偏移（universal binary 要算 arm64 slice 位置）
python3 -c "
import struct
with open('/Applications/Typora.app/Contents/MacOS/Typora','rb') as f:
    magic = f.read(4)
    if magic == b'\xcf\xfa\xed\xfe':  # fat binary
        f.seek(4)
        n = struct.unpack('>I', f.read(4))[0]
        for i in range(n):
            arch, cpu, cpusub, offset, size, align = struct.unpack('>IIIIII', f.read(20))
            print(f'  arch={arch} offset=0x{offset:x} size=0x{size:x}')
    else:
        print(f'single-arch: magic={magic.hex()}')
"
```

---

## 2. 类 & 方法枚举（关键步骤）

**任何版本的 Typora，先用这个扫一遍：**

```bash
BIN="/Applications/Typora.app/Contents/MacOS/Typora"

# 2a. 找所有包含 "License"/"Trial"/"Activation"/"Trial"/"Welcome" 的 ObjC 类
nm -f objc "$BIN" 2>/dev/null | grep -Ei "License|Trail|Activation|Trial|Welcome|Register" | head -50

# 2b. 或者用 class-dump（如果装了）
# brew install class-dump  # 或者 class-dump-z
class-dump "$BIN" 2>/dev/null | grep -E "@interface.*(License|Trail|Welcome)" -A 20

# 2c. 找所有包含 "dayRemains"/"hasLicense"/"showLicense" 的字符串
strings "$BIN" | grep -iE "dayRemains|hasLicense|showLicense|unfill|cannotContonue|TrailEnd|postNotification|preventLicense" | head -30
```

### 你要找的东西

| 目标 | 怎么识别 | 稳定度 |
|------|---------|--------|
| **LicenseManager** | ObjC 类，`@interface LicenseManager : NSObject` | ⭐⭐⭐⭐⭐ 几乎不变 |
| **hasLicense** | `- (BOOL)hasLicense` | ⭐⭐⭐⭐⭐ 几乎不变 |
| **dayRemains** | `- (int)dayRemains` / `dayRemainsFrom:` | ⭐⭐⭐⭐⭐ 几乎不变 |
| **showLicenseIfNeeded** | 无参 void | ⭐⭐⭐⭐⭐ 几乎不变 |
| **cannotContonueUse:** | 带参数 BOOL 返回 | ⭐⭐⭐⭐⭐ 几乎不变 |
| **LicenseWindowController** | NSWindowController 子类 | ⭐⭐⭐⭐⭐ 几乎不变 |
| **LicenseIndex.js** | `LicenseIndex.XXXXXXXX.YYYYYYYY.js` | ⭐⭐ hash 每次变 |

### 如果 `nm` 扫不到（可能 strip 了）

```bash
# 用 strings 暴力搜
strings "$BIN" | grep -E "^(hasLicense|dayRemains|showLicense|unfillLicense|LicenseManager|LicenseWindowController|WelcomeWindowController|showTrailEnd|cannotContonueUse|postNotification|validateDevTrailEnd)$"

# 或者搜 SEL
strings "$BIN" | grep -E "@selector\(|sel_registerName" | head -30
```

---

## 3. 生成 dylib hook（动态）

**基于步骤 2 的发现，自动生成 hook 代码：**

```bash
# 伪代码：扫描到哪些类/方法，就生成哪些 hook
for class in LicenseManager LicenseWindowController WelcomeWindowController; do
  for method in $(nm扫出来的 ${class} 的方法列表); do
    # 分类处理返回值类型
    if method returns BOOL and name matches "hasLicense|shouldPrevent"; then
      gen_hook_return_YES
    elif method returns BOOL and name matches "cannotContonue"; then
      gen_hook_return_NO
    elif method returns int and name matches "dayRemains"; then
      gen_hook_return_36500
    elif method is void and name matches "show|display|present|unfill|post|validate"; then
      gen_hook_nop
    fi
  done
done
```

### v12.m 模板（最通用版本）

当前 `src/typora_enhancer.m` 已经是模板化的 —— 所有 hook 都是运行时 `NSClassFromString` + `@selector` 按名字找，**不依赖任何版本特定的偏移量**。

如果步骤 2 发现新的类/方法，只需往 hook 列表里加一行：
```objc
// 新增 hook（版本 NNNN 发现的）
_h(newClass, @selector(newMethod:), (IMP)_handler_func);
```

---

## 4. 静态 JS Patch（自适应版）

### 4a. 找到新的 JS 文件名

```bash
# 找所有 LicenseIndex chunk（Webpack hash 每次构建都变）
find /Applications/Typora.app -name "LicenseIndex.*.js" -not -name "*.bak*"

# 也找 WelcomeIndex（备用）
find /Applications/Typora.app -name "WelcomeIndex.*.js" -not -name "*.bak*"
```

### 4b. 分析 useState 链（找出 P 和 T 的真实来源）

```bash
LICENSE_JS=$(find /Applications/Typora.app -name "LicenseIndex.*.js" -not -name "*.bak*" | head -1)

# 看所有 useState 调用
grep -oE 'useState\([^)]*\)' "$LICENSE_JS" | head -10

# 看 useMemo / useCallback
grep -oE 'useMemo\([^)]*\)|useCallback\([^)]*\)' "$LICENSE_JS" | head -10

# 看 P = useState 链（P 通常是 license 激活状态）
grep -oE 'P=[A-Za-z]\.[A-Za-z]\.useState\([^)]*\),[A-Za-z]=Object\([A-Za-z]\.[A-Za-z]\)\([A-Za-z],2\),P=[A-Za-z]\[0\]' "$LICENSE_JS"

# 看 T = useState 链（T 通常是 license 流程阶段）
grep -oE 'T=[A-Za-z]\.[A-Za-z]\.useState\([^)]*\),[A-Za-z]=Object\([A-Za-z]\.[A-Za-z]\)\([A-Za-z],2\),T=[A-Za-z]\[0\]' "$LICENSE_JS"
```

### 4c. 自动生成 sed patch

```bash
LICENSE_JS=$(find /Applications/Typora.app -name "LicenseIndex.*.js" -not -name "*.bak*" | head -1)

# Step 1: 找 P 的定义行（第一个 useState 返回赋值给 P）
P_LINE=$(grep -nE ',P=[A-Za-z]\[0\]' "$LICENSE_JS" | head -1 | cut -d: -f1)
echo "P is at line $P_LINE"

# Step 2: 找 T 的定义行
T_LINE=$(grep -nE ',T=[A-Za-z]\[0\]' "$LICENSE_JS" | head -1 | cut -d: -f1)
echo "T is at line $T_LINE"

# Step 3: 备份 + 用 sed 就地替换 P=true
cp "$LICENSE_JS" "${LICENSE_JS}.bak_enhancer"
sed -i '' -E 's/([A-Za-z])=([A-Za-z])\.[A-Za-z]\.useState\([^)]*\),([A-Za-z])=Object\([A-Za-z]\.[A-Za-z]\)\([A-Za-z],2\),P=\3\[0\]/P=true,\1=\2.a.useState(!0),\3=Object(f.a)(\1,2)/' "$LICENSE_JS"
sed -i '' -E 's/([A-Za-z])=([A-Za-z])\.[A-Za-z]\.useState\([^)]*\),([A-Za-z])=Object\([A-Za-z]\.[A-Za-z]\)\([A-Za-z],2\),T=\3\[0\]/T=0,\1=\2.a.useState(0),\3=Object(f.a)(\1,2)/' "$LICENSE_JS"

# main.js: 硬编码 hasLicense
MAIN_JS=$(find /Applications/Typora.app -path "*/appsrc/main.js" | head -1)
if [ -f "$MAIN_JS" ]; then
  grep -q '.bak_enhancer' "$MAIN_JS" || cp "$MAIN_JS" "${MAIN_JS}.bak_enhancer"
  sed -i '' 's/File\.option\.hasLicense/(true)/g' "$MAIN_JS"
fi
```

### 4d. 如果 LicenseIndex.js useState 链完全不同

**终极备用方案 —— 直接让组件不渲染**

```javascript
// 在 LicenseIndex.js 头部注入
if (window.location.hash.includes('license')) {
  // 方案 A: 显示假激活页面
  document.title = 'Typora Activated';
  
  // 方案 B: 在 main.js 里 hook fetch/XHR 拦截 license API 返回
  const origFetch = window.fetch.bind(window);
  window.fetch = function(...args) {
    if (args[0] && String(args[0]).includes('license')) {
      return Promise.resolve(new Response(JSON.stringify({
        status: 'ok',
        activated: true,
        dayRemains: 36500,
        licenseKey: 'TYPORA-ENHANCER-BETA'
      }), {headers: {'Content-Type': 'application/json'}}));
    }
    return origFetch(...args);
  };
}
```

---

## 5. 签名 + 启动

```bash
# 5a. ad-hoc 重签名（必须去掉 runtime flag）
codesign --force --deep --sign - /Applications/Typora.app 2>/dev/null
xattr -d com.apple.quarantine /Applications/Typora.app 2>/dev/null

# 5b. 构建 dylib + 签名
cd $PROJECT_ROOT && make

# 5c. 启动
DYLD_INSERT_LIBRARIES="$HOME/Library/Application Support/TyporaEnhancer/typora_enhancer.dylib" \
/Applications/Typora.app/Contents/MacOS/Typora

# ⚠️ 不能 Finder/Dock 启动！LaunchServices 会清 DYLD_INSERT_LIBRARIES
```

---

## 6. 验证清单

- [ ] 启动后**无试用弹窗**
- [ ] 菜单「Typora」→「我的许可证」→ 显示**已激活**
- [ ] 保存文件正常
- [ ] 导出 PDF / HTML 正常
- [ ] 检查 ObjC hook 是否生效（`hasLicense` → YES, `dayRemains` → 36500）

---

## 7. 已验证的版本

| Typora 版本 | macOS | 架构 | 状态 | 备注 |
|------------|-------|------|------|------|
| 1.14.18 | 15.x | arm64 | ✅ 完美 | ObjC hook + JS patch 都生效 |

**新版本只需跑一次 `scripts/analyze.sh`，对照 SKILL 步骤 2-4 即可生成适配。**

---

## 8. 故障排查 & 回退

### 8a. 快速一键重置（先试这个）
```bash
bash uninstall.sh && make clean && make && bash install.sh
```

### 8b. 场景诊断

**崩溃（PID 秒死）**
```bash
LATEST=$(ls -t ~/Library/Logs/DiagnosticReports/Typora*.ips 2>/dev/null | head -1)
grep -E "EXC_BAD|SIGSEGV|typora_enhancer" "$LATEST" | head -20
# 可能原因：hook 了不响应该 selector 的类 → 用 analyze.sh 再确认一次类名
```

**启动成功但试用弹窗还在**
```bash
# Finder/Dock 启动会清 DYLD_INSERT_LIBRARIES！
pgrep -fa Typora | grep -c /bin/zsh  # 应该 >0
# 验证 dylib 加载
DYLD_PRINT_LIBRARIES=1 bash ~/bin/typora 2>&1 | grep typora_enhancer
```

**许可证页显示"未激活"但无弹窗**
```bash
# ObjC hook 生效了，JS patch 没生效
grep -c 'P=true' /Applications/Typora.app/.../LicenseIndex*.js
grep -c '\(true\)' /Applications/Typora.app/.../main.js
# → 用 analyze.sh 看新 JS 的 useState 链，更新 install.sh 的 sed
```

**"cannot be verified by developer"**
```bash
xattr -d com.apple.quarantine /Applications/Typora.app
codesign --force --deep --sign - /Applications/Typora.app
```

**SIP / codesign runtime flag**
```bash
codesign -dv /Applications/Typora.app 2>&1 | grep flags
# 应该不含 "runtime"
csrutil status
```

### 8c. 手动回退
```bash
bash uninstall.sh
# 或者手动还原 JS 备份
find /Applications/Typora.app -name "*.bak_enhancer" | while read b; do mv "$b" "${b%.bak_enhancer}"; done
```

---

## 9. 关键原则

1. **ObjC hook 永远优先** —— 只要 `LicenseManager` 类存在，hook 就生效，和 JS 层无关
2. **按名字找，不按偏移找** —— `NSClassFromString` + `@selector` 是版本无关的
3. **JS patch 是锦上添花** —— 功能解锁靠 ObjC hook，JS patch 只是让 UI 显示已激活
4. **WKWebView 注入兜底** —— 每秒强制注入 JS state，对抗 JS 层重置
5. **Finder 启动永远不行** —— DYLD_INSERT_LIBRARIES 必须终端直接启动

---

## 给 AI 的 checklist

拿到一个新版本 Typora：

```
□ 跑 scripts/analyze.sh → 拿到类名和 JS 文件名
□ 对比旧版本，看 LicenseManager 方法签名变了没
□ 如果变了 → 改 typora_enhancer.m 里的 _h() 调用
□ 找新的 LicenseIndex.js
□ 如果 useState 链和 v1.14.18 一样 → 直接用现有 sed patch
□ 如果不一样 → 用 grep 找 P 和 T 的定义，写新 sed
□ make && bash install.sh && ~/bin/typora
□ 验证：无弹窗 + 许可证页显示已激活
□ 记录到 versions/YYYY-MM-DD_版本号.md
```
