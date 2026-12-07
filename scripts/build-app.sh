#!/bin/bash
# Builds MacClip.app: compiles the SPM executable, assembles the bundle and
# ad-hoc signs it (this machine has no Developer ID certificate).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"
cd "$ROOT"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG" --product MacClip
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="$ROOT/build/MacClip.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/MacClip" "$APP/Contents/MacOS/MacClip"
chmod +x "$APP/Contents/MacOS/MacClip"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Ad-hoc signature: enough to launch locally, not for distribution.
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || {
  echo "!! codesign failed" >&2
  exit 1
}

echo "==> built $APP"
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Signature|Format" || true