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
# Ký bằng chứng chỉ riêng (scripts/create-signing-identity.sh) để giữ quyền Accessibility
# qua các lần build lại; chưa có chứng chỉ thì ký tạm (ad-hoc).
IDENTITY="VietType Local Signing"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$IDENTITY" "$STAGE"
else
    echo "    Chưa có chứng chỉ ký riêng: ký tạm. Chạy ./scripts/create-signing-identity.sh để khỏi cấp quyền lại mỗi lần build."
    codesign --force --sign - "$STAGE"
fi

echo "==> Cài vào $DEST"
pkill -x "$APP_NAME" || true
rm -rf "$DEST"
cp -R "$STAGE" "$DEST"
open "$DEST"

echo "==> Xong. Biểu tượng V/E đã hiện trên thanh menu."
echo "    Lần đầu: cấp quyền cho VietType trong"
echo "    System Settings → Privacy & Security → Accessibility."
