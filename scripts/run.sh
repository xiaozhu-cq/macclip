#!/bin/bash
# Build (if needed) and launch MacClip.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -d build/MacClip.app ]; then
  ./scripts/build-app.sh release
fi

open -a "$ROOT/build/MacClip.app"
echo "MacClip 已启动，菜单栏查看图标；按 ⌥⌘V 呼出面板。"
