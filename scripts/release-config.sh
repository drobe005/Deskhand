#!/bin/bash
#
# Shared settings for the release scripts. Sourced, never run.
#
# The Xcode project and scheme still say ScreenResize. Only the built product
# and its bundle identifier are Deskhand. See CLAUDE.md.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP_NAME="Deskhand"
BUNDLE_ID="com.deiondrickroberts.Deskhand"
TEAM_ID="S77K343D39"
SIGNING_IDENTITY="Developer ID Application"
ENTITLEMENTS="$REPO_ROOT/ScreenResize/ScreenResize.entitlements"

# Outside the repo on purpose: the repo is under iCloud-synced ~/Documents,
# and codesign refuses anything the file provider has stamped. See CLAUDE.md.
DERIVED_DATA="${SCREENRESIZE_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/Deskhand}"
RELEASE_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"
DIST_DIR="$DERIVED_DATA/dist"

# A notarytool keychain profile. It holds the Apple ID and its app-specific
# password, so neither is written in this repo or passed on a command line.
# Create it once:
#   xcrun notarytool store-credentials Deskhand-Notarization --team-id S77K343D39
NOTARY_PROFILE="${DESKHAND_NOTARY_PROFILE:-Deskhand-Notarization}"

# The version the built app reports, e.g. 0.1.0.
app_version() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$1/Contents/Info.plist"
}

dmg_path() {
  echo "$DIST_DIR/$APP_NAME-$(app_version "$RELEASE_APP").dmg"
}
