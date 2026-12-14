#!/bin/bash
# Kiểm thử engine, build VietType cho Apple Silicon, cài vào /Applications và mở app.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="VietType"
DEST="/Applications/$APP_NAME.app"
STAGE="$ROOT/.build/$APP_NAME.app"

cd "$ROOT"

echo "==> Kiểm thử engine"
swift run -c release EngineChecks

echo "==> Build $APP_NAME (arm64)"
swift build -c release --arch arm64 --product "$APP_NAME"
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

echo "==> Đóng gói $APP_NAME.app"
rm -rf "$STAGE"
mkdir -p "$STAGE/Contents/MacOS"
cp "$BIN_DIR/$APP_NAME" "$STAGE/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$STAGE/Contents/Info.plist"
codesign --force --sign - "$STAGE"

echo "==> Cài vào $DEST"
pkill -x "$APP_NAME" || true
rm -rf "$DEST"
cp -R "$STAGE" "$DEST"
open "$DEST"

echo "==> Xong. Biểu tượng V/E đã hiện trên thanh menu."
echo "    Lần đầu (hoặc sau mỗi lần build lại): cấp quyền cho VietType trong"
echo "    System Settings → Privacy & Security → Accessibility."
