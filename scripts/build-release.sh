#!/bin/zsh
# Builds a Release "SteelSeries Have Fun.app" and installs it in /Applications.
#
# Signing: uses the first "Developer ID Application" or "Apple Development" identity in the
# keychain if there is one, otherwise ad-hoc. With ad-hoc signing, macOS ties the Input
# Monitoring permission to this exact build, so grant it to the /Applications copy and
# re-grant after reinstalling.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="SteelSeries Have Fun.app"
DERIVED="build/ReleaseDerivedData"
DEST="/Applications/$APP_NAME"

IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
  | grep -E '"(Developer ID Application|Apple Development):' | head -1 \
  | sed -E 's/.*"(.*)"/\1/' || true)
SIGN_ARGS=(CODE_SIGN_IDENTITY="${IDENTITY:--}" CODE_SIGN_STYLE=Manual)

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
