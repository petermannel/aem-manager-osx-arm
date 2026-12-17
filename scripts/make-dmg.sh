#!/bin/bash
# Builds the Release app and packs it into build/AEM-Manager-<version>.dmg: a window with a
# background, the app on the left and a link to Applications on the right.
#
# Needs Xcode and create-dmg (brew install create-dmg). create-dmg arranges the window through
# the Finder, so run it in a logged-in session; macOS may ask once to allow controlling the Finder.
# To change the icon or the background, edit scripts/artwork/make-artwork.swift and run
#   swift scripts/artwork/make-artwork.swift .
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
APP_NAME="AEM Manager"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/aem-manager-osx/Info.plist")"
DMG="$BUILD/AEM-Manager-$VERSION.dmg"

command -v create-dmg >/dev/null || { echo "create-dmg is missing: brew install create-dmg" >&2; exit 1; }

echo "== Building AEM Manager $VERSION (Release)"
rm -rf "$BUILD/stage" "$BUILD/AppIcon.iconset" "$DMG"
mkdir -p "$BUILD/stage"
xcodebuild -project "$ROOT/aem-manager-osx.xcodeproj" -scheme aem-manager-osx -configuration Release \
    -derivedDataPath "$BUILD/DerivedData" build > "$BUILD/xcodebuild.log" 2>&1 \
    || { tail -20 "$BUILD/xcodebuild.log"; exit 1; }
ditto "$BUILD/DerivedData/Build/Products/Release/aem-manager-osx.app" "$BUILD/stage/$APP_NAME.app"

echo "== Preparing background and volume icon"
tiffutil -cathidpicheck "$ROOT/scripts/dmg/background.png" "$ROOT/scripts/dmg/background@2x.png" \
    -out "$BUILD/background.tiff" 2>/dev/null
mkdir "$BUILD/AppIcon.iconset"
cp "$ROOT"/aem-manager-osx/Assets.xcassets/AppIcon.appiconset/icon_*.png "$BUILD/AppIcon.iconset/"
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$BUILD/AppIcon.icns"

echo "== Creating $DMG"
create-dmg \
    --volname "$APP_NAME $VERSION" \
    --volicon "$BUILD/AppIcon.icns" \
    --background "$BUILD/background.tiff" \
    --window-pos 200 120 \
    --window-size 660 428 \
    --icon-size 128 \
    --text-size 13 \
    --icon "$APP_NAME.app" 170 190 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 490 190 \
    "$DMG" "$BUILD/stage" > "$BUILD/create-dmg.log" 2>&1 \
    || { tail -20 "$BUILD/create-dmg.log"; exit 1; }

hdiutil verify "$DMG" > /dev/null
echo "== Done: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
