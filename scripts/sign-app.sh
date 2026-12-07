#!/bin/bash
# Signs a .app bundle.
#
# Prefers the stable local identity "MacClip Local Signing" (keychain
# macclip-signing). That matters: TCC binds an Accessibility grant to the code
# requirement, and an ad-hoc signature's requirement is its cdhash — so every
# rebuild silently invalidates the grant. With a certificate the requirement
# becomes "identifier + certificate root", which survives rebuilds.
#
# Falls back to ad-hoc signing when the keychain is absent (e.g. on another Mac).
set -euo pipefail

APP="${1:?usage: sign-app.sh <path-to.app>}"
KEYCHAIN="macclip-signing"
KEYCHAIN_PASSWORD="macclip"
IDENTITY_NAME="MacClip Local Signing"

IDENTITY="$(security find-identity "$KEYCHAIN" 2>/dev/null | grep "$IDENTITY_NAME" | head -1 | awk -F'"' '{print $2}' || true)"

if [ -n "${IDENTITY:-}" ]; then
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null 2>&1 || true
  if codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" --timestamp=none "$APP" >/dev/null 2>&1; then
    echo "    signed with: $IDENTITY"
    exit 0
  fi
  echo "    !! stable identity signing failed, falling back to ad-hoc" >&2
fi

codesign --force --sign - --timestamp=none "$APP" >/dev/null
echo "    signed: ad-hoc"
