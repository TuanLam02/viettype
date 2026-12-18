# VietType

Bộ gõ tiếng Việt Telex nhẹ cho macOS (Apple Silicon và Intel). App chạy ngầm trên thanh menu, không hiện trên Dock.

- Biểu tượng **V**: đang gõ tiếng Việt. **E**: đang gõ tiếng Anh. Nhấn rồi nhả **Command+Shift** để đổi (nhấn kèm phím khác như ⌘⇧Z thì không đổi).
- **⚠︎**: chưa được cấp quyền Accessibility.
- **🔒**: một app đang bật Secure Input (ô mật khẩu, Terminal…), macOS tạm chặn mọi bộ gõ kiểu này.

## Tải về và dùng ngay

1. Vào trang [Releases](https://github.com/TuanLam02/viettype/releases), tải file `VietType-x.y.dmg` mới nhất.
2. Mở file `.dmg`, kéo **VietType** vào thư mục **Applications**.
3. Mở VietType trong Applications. Lần đầu macOS báo không mở được vì app không đến từ App Store hay nhà phát triển đã đăng ký với Apple: vào **System Settings → Privacy & Security**, kéo xuống, bấm **Open Anyway**.
4. Khi VietType xin quyền, bật **VietType** trong **Privacy & Security → Accessibility**.
5. Thoát các bộ gõ tiếng Việt khác (GoTiengViet, EVKey, OpenKey, UniKey…).

App tự bật **Khởi động cùng máy** ở lần mở đầu tiên. File `.dmg` chạy được trên cả chip Apple Silicon và Intel, macOS 13 trở lên.

Tạo file `.dmg` mới (trên máy có chứng chỉ ký): `./scripts/package.sh`, kết quả ở `.build/VietType-<phiên bản>.dmg`. Phiên bản lấy từ `CFBundleShortVersionString` trong `Resources/Info.plist`. Các bản được ký cùng một chứng chỉ thì máy đã cấp quyền không phải cấp lại khi cập nhật.

## Cài từ mã nguồn

Yêu cầu: macOS 13 trở lên, có Command Line Tools (không cần Xcode).

```bash
xcode-select --install          # bỏ qua nếu máy đã có
git clone https://github.com/TuanLam02/viettype.git
cd viettype
./scripts/create-signing-identity.sh   # chỉ chạy một lần trên mỗi máy
./scripts/install.sh
```

`install.sh` chạy bộ kiểm thử, build, cài vào `/Applications/VietType.app` rồi mở app. Sau đó:

1. Thoát các bộ gõ tiếng Việt khác (GoTiengViet, EVKey, OpenKey, UniKey…) để không bị thêm dấu hai lần.
2. Vào **System Settings → Privacy & Security → Accessibility**, bật **VietType**.

## Cập nhật

```bash
git pull
./scripts/install.sh
```

`create-signing-identity.sh` tạo một chứng chỉ ký riêng trong Keychain đăng nhập bằng công cụ có sẵn của macOS. Nhờ chứng chỉ cố định này, quyền Accessibility được giữ qua các lần build lại. Nếu bỏ qua bước đó, app chỉ được ký tạm (ad-hoc) và **mỗi lần build lại** phải vào Accessibility xoá VietType cũ bằng nút **−** rồi bật lại.

## Cách gõ

Telex: `s f r x j` = sắc, huyền, hỏi, ngã, nặng; `z` = xoá dấu; `aa ee oo` = â ê ô; `aw ow uw` = ă ơ ư; `dd` = đ; gõ lặp phím để huỷ (`ass` → `as`). Có thể gõ dấu ở cuối từ (`vietej` → `việt`). Từ không phải tiếng Việt (`class`, `windows`) được giữ nguyên.

`thuowr` → `thuở` (gõ thêm `w`: `thưở`). Chỉ cần một `w` cho `ươ`: `dduwocj` → `được`, `huwongs` → `hướng` (gõ `dduwowcj` cũng được). `w` → `ư`, gõ thêm `w` thì về lại chữ `w` (`ww` → `w`, `tww` → `tw`). Gõ `www` vẫn ra `www`, nên gõ địa chỉ web vẫn đúng.

Gõ xong một từ rồi cách ra, xoá ngược về sát cuối từ đó thì sửa dấu tiếp được (`xin chao`, dấu cách, xoá, `f` → `xin chào`). Chỉ nhớ từ gần nhất; bấm chuột, mũi tên, Enter hoặc đổi app thì quên.

Kiểu đặt dấu mặc định là `òa, úy`; đổi sang `oà, uý` trong menu.

## Cấu trúc

- `Sources/VietEngine`: bộ xử lý Telex và kiểm tra chính tả, Swift thuần.
- `Sources/VietType`: app thanh menu, bắt phím (CGEventTap) và gửi chữ đã thêm dấu.
- `Sources/EngineChecks`: bộ kiểm thử engine, chạy bằng `swift run EngineChecks`.
