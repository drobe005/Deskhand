#!/bin/bash
#
# Put the signed Release app in a DMG with an Applications shortcut, and sign
# the DMG.
#
# Usage:
#   ./scripts/make-dmg.sh
#
# Prints the DMG's path on the last line.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/release-config.sh"

if [ ! -d "$RELEASE_APP" ]; then
  echo "error: $RELEASE_APP not found. Run ./scripts/build.sh Release first." >&2
  exit 1
fi

DMG="$(dmg_path)"
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/deskhand-dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT

mkdir -p "$DIST_DIR"
rm -f "$DMG"

# ditto keeps the signature intact; cp -R can drop extended attributes.
ditto "$RELEASE_APP" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

echo "==> Creating $(basename "$DMG")"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -fs HFS+ -format UDZO -quiet "$DMG"

codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$DMG"
codesign --verify --strict "$DMG"

echo "==> DMG ready"
echo "$DMG"
