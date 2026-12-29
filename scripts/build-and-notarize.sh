#!/bin/bash
#
# Tests, Release build, signing, DMG, notarization. Stops at the first failure.
#
# Usage:
#   ./scripts/build-and-notarize.sh [--skip-notarize]
#
# --skip-notarize stops after the signed DMG, for checking a build locally.
# Such a DMG is NOT fit to give to anyone: Gatekeeper will block it.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/release-config.sh"
cd "$REPO_ROOT"

SKIP_NOTARIZE=false
if [ "${1:-}" = "--skip-notarize" ]; then SKIP_NOTARIZE=true; fi

./scripts/test.sh
./scripts/build.sh Release
./scripts/sign-for-notarization.sh
./scripts/make-dmg.sh

if $SKIP_NOTARIZE; then
  echo "==> Skipped notarization. Not for distribution: $(dmg_path)"
  exit 0
fi

./scripts/notarize.sh
