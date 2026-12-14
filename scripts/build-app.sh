#!/bin/bash
# Kiểm thử engine, build VietType (chạy được trên cả chip Apple Silicon và Intel),
# đóng gói thành .build/VietType.app và ký. In ra đường dẫn app ở dòng cuối.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="VietType"
STAGE="$ROOT/.build/$APP_NAME.app"

cd "$ROOT"

echo "==> Kiểm thử engine" >&2
swift run -c release EngineChecks >&2

BINARIES=()
for ARCH in arm64 x86_64; do
    echo "==> Build $APP_NAME ($ARCH)" >&2
    swift build -c release --arch "$ARCH" --product "$APP_NAME" >&2
    BINARIES+=("$(swift build -c release --arch "$ARCH" --show-bin-path)/$APP_NAME")
done

echo "==> Đóng gói $APP_NAME.app" >&2
rm -rf "$STAGE"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
lipo -create "${BINARIES[@]}" -output "$STAGE/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$STAGE/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$STAGE/Contents/Resources/AppIcon.icns"

# Ký bằng chứng chỉ riêng (scripts/create-signing-identity.sh) để giữ quyền Accessibility
# qua các lần cập nhật; chưa có chứng chỉ thì ký tạm (ad-hoc).
IDENTITY="VietType Local Signing"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$IDENTITY" "$STAGE" >&2
else
    echo "    Chưa có chứng chỉ ký riêng: ký tạm. Chạy ./scripts/create-signing-identity.sh để khỏi cấp quyền lại mỗi lần cập nhật." >&2
    codesign --force --sign - "$STAGE" >&2
fi

echo "$STAGE"
