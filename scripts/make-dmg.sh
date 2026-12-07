#!/bin/bash
# Builds a universal (arm64 + x86_64), macOS 15+ MacClip.app and packages it as a
# drag-to-Applications DMG for sharing. Does not touch build/MacClip.app.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MacClip"
cd "$ROOT"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist 2>/dev/null || echo 1.0)"
DIST="$ROOT/dist"
STAGE="$ROOT/.build/dmg-stage"

echo "==> building universal release (arm64 + x86_64)"
swift build -c release --product "$APP_NAME" --arch arm64 --arch x86_64 >/dev/null

BIN="$ROOT/.build/apple/Products/Release/$APP_NAME"
if [ ! -f "$BIN" ]; then
  BIN="$(swift build -c release --product "$APP_NAME" --show-bin-path)/$APP_NAME"
fi

APP="$STAGE/$APP_NAME.app"
rm -rf "$STAGE"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature (no Developer ID on this machine).
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1

cat > "$STAGE/第一次打开前请读我.txt" <<'TXT'
MacClip — 菜单栏剪贴板历史工具
================================

【安装】
把 MacClip 拖到「应用程序」文件夹。

【第一次打开被系统拦下怎么办】
本 App 没有 Apple 开发者签名（免费分发），macOS 会提示「无法打开，因为无法验证开发者」。
放行方法（二选一）：

方法一（推荐）：
  双击打开，被拦下后 → 打开「系统设置 → 隐私与安全性」→ 页面下方找到
  「已阻止使用 MacClip」→ 点「仍要打开」→ 输入密码 → 再点一次「打开」。

方法二（终端命令，一次搞定）：
  xattr -dr com.apple.quarantine /Applications/MacClip.app

【必须授权「辅助功能」才能一键粘贴】
系统设置 → 隐私与安全性 → 辅助功能 → 找到 MacClip → 打开开关。
（注意是「辅助功能」，不是「登录项」。）
不授权也能用，只是回车仅复制到剪贴板，需要自己按 ⌘V。

【怎么用】
  ⌥⌘V        在鼠标旁呼出面板
  ↑ ↓         选择
  ↵           直接粘贴到刚才的 App
  ⌘↵          只复制
  ⌘1…⌘9       直接粘贴第 N 条
  ⌘P / ⌘⌫     置顶 / 删除
  Esc         关闭

【数据在哪】
  ~/Library/Application Support/MacClip/
  全部内容只存本机，不联网。
TXT

echo "==> creating DMG"
DMG="$DIST/$APP_NAME-$VERSION-macOS15-universal.dmg"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

echo "==> $DMG"
lipo -info "$APP/Contents/MacOS/$APP_NAME" | sed 's/^/    /'
du -sh "$DMG" | sed 's/^/    size: /'
