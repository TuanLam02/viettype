#!/bin/bash
# Tạo chứng chỉ ký riêng trên máy này (chỉ dùng công cụ có sẵn của macOS).
# Ký VietType bằng chứng chỉ cố định thì quyền Accessibility được giữ qua các lần build lại.
# Chỉ cần chạy một lần trên mỗi máy.
set -euo pipefail

IDENTITY="VietType Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$IDENTITY" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "Chứng chỉ \"$IDENTITY\" đã có sẵn, không cần tạo lại."
    exit 0
fi

WORK="$(mktemp -d)"
# Khoá bí mật chỉ nằm tạm ở đây rồi bị xoá ngay sau khi nhập vào Keychain.
trap 'rm -rf "$WORK"' EXIT
PASS="$(openssl rand -hex 16)"

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" \
    -subj "/CN=$IDENTITY" \
    -addext "basicConstraints=critical,CA:false" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null

openssl pkcs12 -export -name "$IDENTITY" \
    -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/identity.p12" -passout "pass:$PASS"

# Chỉ cho phép công cụ codesign dùng khoá này.
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null

echo "Đã tạo chứng chỉ \"$IDENTITY\" trong Keychain đăng nhập."
