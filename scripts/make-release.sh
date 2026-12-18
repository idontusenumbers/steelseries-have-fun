#!/bin/bash
# Builds the signed Release app (via build-release.sh) and packages it for a GitHub Release:
#   dist/SteelSeries-Have-Fun-<version>.zip and .dmg
# Then, if a tag is given:  scripts/make-release.sh v1.0  → creates the GitHub Release with both.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-release.sh
APP="build/ReleaseDerivedData/Build/Products/Release/SteelSeries Have Fun.app"
VERSION=$(defaults read "$PWD/$APP/Contents/Info.plist" CFBundleShortVersionString)
NAME="SteelSeries-Have-Fun-$VERSION"
rm -rf dist && mkdir -p dist/dmg

echo "==> Zipping"
ditto -c -k --keepParent "$APP" "dist/$NAME.zip"

echo "==> Making disk image"
ditto "$APP" "dist/dmg/SteelSeries Have Fun.app"
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname "SteelSeries Have Fun" -srcfolder dist/dmg -ov -format UDZO "dist/$NAME.dmg"
rm -rf dist/dmg
codesign --verify --strict "$APP"
ls -lh dist

if [[ $# -ge 1 ]]; then
  TAG="$1"
  echo "==> Creating GitHub Release $TAG"
  gh release create "$TAG" "dist/$NAME.dmg" "dist/$NAME.zip" \
    --title "SteelSeries Have Fun $VERSION" --notes-file scripts/release-notes.md
fi
