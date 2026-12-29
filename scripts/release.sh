#!/bin/bash
#
# Build, notarize and publish a GitHub release with the DMG attached.
#
# Usage:
#   ./scripts/release.sh v0.1.0 ["Release notes"]
#
# The tag must match the app's version (MARKETING_VERSION in the Xcode
# project): v0.1.0 for 0.1.0, v0.1.0-beta.1 for a prerelease of it. Bump the
# version in the project first, commit, then run this.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/release-config.sh"
cd "$REPO_ROOT"

if [ $# -lt 1 ]; then
  echo "Usage: $0 <tag> [release-notes]" >&2
  echo "  $0 v0.1.0 'First release of Deskhand'" >&2
  exit 1
fi

TAG="$1"
NOTES="${2:-$APP_NAME $TAG}"

if [ -n "$(git status --porcelain)" ]; then
  echo "error: uncommitted changes. A release is built from a commit." >&2
  exit 1
fi

./scripts/build-and-notarize.sh

VERSION="$(app_version "$RELEASE_APP")"
case "$TAG" in
  "v$VERSION" | "v$VERSION"-*) ;;
  *)
    echo "error: tag $TAG does not match the app's version $VERSION." >&2
    exit 1
    ;;
esac

PRERELEASE_FLAG=()
case "$TAG" in
  *alpha* | *beta* | *rc*) PRERELEASE_FLAG=(--prerelease) ;;
esac

DMG="$(dmg_path)"
echo "==> Publishing $TAG with $(basename "$DMG")"
gh release create "$TAG" "$DMG" --title "$APP_NAME $TAG" --notes "$NOTES" \
  --target "$(git rev-parse HEAD)" ${PRERELEASE_FLAG[@]+"${PRERELEASE_FLAG[@]}"}

echo "==> Released: $(gh release view "$TAG" --json url --jq .url)"
