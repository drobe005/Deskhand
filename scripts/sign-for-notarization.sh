#!/bin/bash
#
# Sign the Release app the way the notary service requires: Developer ID,
# hardened runtime, secure timestamp, inside out. Then check the result.
#
# Usage:
#   ./scripts/sign-for-notarization.sh [/path/to/Deskhand.app]
#
# The Release configuration already signs with Developer ID. This pass exists
# because the embedded ScreenResizeCore framework is built ad hoc, and a
# notarized app may not contain ad hoc code.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/release-config.sh"

APP_PATH="${1:-$RELEASE_APP}"
if [ ! -d "$APP_PATH" ]; then
  echo "error: $APP_PATH not found. Run ./scripts/build.sh Release first." >&2
  exit 1
fi

echo "==> Signing $APP_PATH"

# Nested code first: a signature seals what is inside it.
if [ -d "$APP_PATH/Contents/Frameworks" ]; then
  find "$APP_PATH/Contents/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) -print0 |
    while IFS= read -r -d '' nested; do
      echo "    $(basename "$nested")"
      codesign --force --sign "$SIGNING_IDENTITY" --timestamp --options runtime "$nested"
    done
fi

codesign --force --sign "$SIGNING_IDENTITY" --timestamp --options runtime \
  --entitlements "$ENTITLEMENTS" "$APP_PATH"

echo "==> Checking the signature"
codesign --verify --deep --strict "$APP_PATH"

DETAILS="$(codesign -d --verbose=4 "$APP_PATH" 2>&1)"
fail() { echo "error: $1" >&2; exit 1; }
echo "$DETAILS" | grep -q "^Identifier=$BUNDLE_ID$" || fail "bundle identifier is not $BUNDLE_ID"
echo "$DETAILS" | grep -q "^TeamIdentifier=$TEAM_ID$" || fail "team is not $TEAM_ID"
echo "$DETAILS" | grep -q "Authority=Developer ID Application" || fail "not signed with Developer ID"
echo "$DETAILS" | grep -q "flags=.*runtime" || fail "hardened runtime is off"
echo "$DETAILS" | grep -q "^Timestamp=" || fail "no secure timestamp"
if codesign -d --entitlements - "$APP_PATH" 2>/dev/null | grep -q "get-task-allow"; then
  fail "get-task-allow is set; the notary service rejects it"
fi

echo "==> Signed: $APP_NAME $(app_version "$APP_PATH"), Developer ID, hardened runtime, timestamped"
