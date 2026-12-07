#!/bin/bash
# Writes dist/manifest.json for the auto-update checker.
#
# usage: ./scripts/make-manifest.sh <base-url> ["更新说明"]
#   base-url = 存放 DMG 的目录地址，例如
#     https://raw.githubusercontent.com/<user>/<repo>/main/releases
#     https://example.com/macclip
#
# 生成的 manifest.json 里 url 指向 "<base-url>/<dmg 文件名>"。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BASE_URL="${1:-}"
NOTES="${2:-}"
DMG="$(ls -t dist/*.dmg 2>/dev/null | head -1 || true)"

if [ -z "$DMG" ]; then
  echo "没有找到 dist/*.dmg，先运行 ./scripts/make-dmg.sh" >&2
  exit 1
fi
if [ -z "$BASE_URL" ]; then
  echo "缺少 base-url。示例：" >&2
  echo "  ./scripts/make-manifest.sh https://raw.githubusercontent.com/me/macclip/main/releases \"修复若干问题\"" >&2
  exit 1
fi

APP=".build/dmg-stage/MacClip.app/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP" 2>/dev/null || echo 1.0)"
NAME="$(basename "$DMG")"
SIZE="$(stat -f%z "$DMG")"
SHA="$(shasum -a 256 "$DMG" | awk '{print $1}')"
URL="${BASE_URL%/}/$NAME"

cat > dist/manifest.json <<JSON
{
  "version": "$VERSION",
  "url": "$URL",
  "notes": "$NOTES",
  "size": $SIZE,
  "sha256": "$SHA"
}
JSON

echo "==> dist/manifest.json"
cat dist/manifest.json
echo
echo "把这个 manifest.json 和 ${NAME} 一起上传到 ${BASE_URL}"
echo "然后在 MacClip 设置 → 更新 里填 manifest.json 的完整地址。"
