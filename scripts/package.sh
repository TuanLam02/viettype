#!/bin/bash
# Đóng gói VietType thành file .dmg để tải về máy khác: mở file, kéo VietType vào Applications.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
DMG="$ROOT/.build/VietType-$VERSION.dmg"

STAGE="$("$ROOT/scripts/build-app.sh" | tail -1)"

echo "==> Tạo $DMG"
CONTENT="$(mktemp -d)"
trap 'rm -rf "$CONTENT"' EXIT
cp -R "$STAGE" "$CONTENT/"
ln -s /Applications "$CONTENT/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "VietType $VERSION" -srcfolder "$CONTENT" -format UDZO -fs HFS+ "$DMG"

echo "==> Xong: $DMG"
