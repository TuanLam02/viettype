#!/bin/bash
# Build VietType, cài vào /Applications và mở app.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="/Applications/VietType.app"

STAGE="$("$ROOT/scripts/build-app.sh" | tail -1)"

echo "==> Cài vào $DEST"
pkill -x VietType || true
rm -rf "$DEST"
cp -R "$STAGE" "$DEST"
open "$DEST"

echo "==> Xong. Biểu tượng V/E đã hiện trên thanh menu."
echo "    Lần đầu: cấp quyền cho VietType trong"
echo "    System Settings → Privacy & Security → Accessibility."
