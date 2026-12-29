#!/bin/bash
#
# Send a signed DMG to Apple's notary service, wait, and staple the ticket.
#
# Usage:
#   ./scripts/notarize.sh [/path/to/Deskhand-x.y.z.dmg]
#
# Needs the notarytool keychain profile named in release-config.sh. Create it
# once; notarytool asks for the Apple ID and an app-specific password:
#   xcrun notarytool store-credentials Deskhand-Notarization --team-id S77K343D39

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/release-config.sh"

DMG="${1:-$(dmg_path)}"
if [ ! -f "$DMG" ]; then
  echo "error: $DMG not found. Run ./scripts/make-dmg.sh first." >&2
  exit 1
fi

if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  echo "error: no notarytool keychain profile named \"$NOTARY_PROFILE\"." >&2
  echo "Create it once with:" >&2
  echo "  xcrun notarytool store-credentials $NOTARY_PROFILE --team-id $TEAM_ID" >&2
  exit 1
fi

echo "==> Submitting $(basename "$DMG") to the notary service"
RESULT_FILE="$(mktemp "${TMPDIR:-/tmp}/deskhand-notary.XXXXXX")"
trap 'rm -f "$RESULT_FILE"' EXIT

xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait | tee "$RESULT_FILE"

if ! grep -q "status: Accepted" "$RESULT_FILE"; then
  SUBMISSION_ID="$(awk '/^ *id:/ {print $2; exit}' "$RESULT_FILE")"
  echo "error: notarization was not accepted." >&2
  if [ -n "$SUBMISSION_ID" ]; then
    echo "==> Apple's log:" >&2
    xcrun notarytool log "$SUBMISSION_ID" --keychain-profile "$NOTARY_PROFILE" >&2 || true
  fi
  exit 1
fi

echo "==> Stapling the ticket"
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"

# Gatekeeper's own verdict, which is what a downloader's Mac will apply.
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"

echo "==> Notarized and stapled: $DMG"
