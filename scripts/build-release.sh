#!/bin/zsh
# Builds a Release "SteelSeries Have Fun.app" and installs it in /Applications.
#
# Signing: see below. Without a certificate the app is signed ad hoc, and macOS ties the Input
# Monitoring permission to that exact build, so it has to be re-granted after each reinstall.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="SteelSeries Have Fun.app"
DERIVED="build/ReleaseDerivedData"
DEST="/Applications/$APP_NAME"

# An "Apple Development" (or "Developer ID Application") certificate gives the app the same
# signature on every build, so macOS keeps its Input Monitoring permission. The team ID is read
# from Xcode's signed-in accounts (or $SSHF_TEAM) and never stored in the repo.
IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
  | grep -E '"(Developer ID Application|Apple Development):' | head -1 \
  | sed -E 's/.*"(.*)"/\1/' || true)
TEAM="${SSHF_TEAM:-}"
if [[ -n "$IDENTITY" && -z "$TEAM" ]]; then
  TEAM=$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null \
    | sed -nE 's/.*teamID = ([A-Z0-9]+);.*/\1/p' | head -1 || true)
fi
if [[ -n "$IDENTITY" && -n "$TEAM" ]]; then
  SIGN_ARGS=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM="$TEAM")
else
  IDENTITY=""
  SIGN_ARGS=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=-)
fi

echo "==> Building Release (signing: ${IDENTITY:-ad-hoc})"
xcodebuild -project SteelSeriesHaveFun.xcodeproj -scheme SteelSeriesHaveFun \
  -configuration Release -derivedDataPath "$DERIVED" "${SIGN_ARGS[@]}" build -quiet

BUILT="$DERIVED/Build/Products/Release/$APP_NAME"
codesign --verify --deep --strict "$BUILT"

if pgrep -x "SteelSeries Have Fun" >/dev/null; then
  echo "==> Quitting the running app"
  osascript -e 'quit app "SteelSeries Have Fun"' || true
  sleep 1
fi

# The app used to be called "Steel Series Have Fun"; move that old copy to the Trash.
OLD="/Applications/Steel Series Have Fun.app"
if [[ -d "$OLD" ]]; then
  pkill -x "Steel Series Have Fun" || true
  echo "==> Moving the old $OLD to the Trash"
  osascript -e "tell application \"Finder\" to delete POSIX file \"$OLD\"" >/dev/null
fi

echo "==> Installing to $DEST"
rm -rf "$DEST"
ditto "$BUILT" "$DEST"
codesign -dv "$DEST" 2>&1 | grep -E '^(Identifier|Signature|TeamIdentifier)' || true
echo "Done: $DEST"
