# VietType

Bộ gõ tiếng Việt Telex nhẹ cho macOS (Apple Silicon). App chạy ngầm trên thanh menu, không hiện trên Dock.

- Biểu tượng **V**: đang gõ tiếng Việt. **E**: đang gõ tiếng Anh. Nhấn rồi nhả **Ctrl+Shift** để đổi.
- **⚠︎**: chưa được cấp quyền Accessibility.
- **🔒**: một app đang bật Secure Input (ô mật khẩu, Terminal…), macOS tạm chặn mọi bộ gõ kiểu này.

## Cài trên máy mới

Yêu cầu: macOS 13 trở lên, chip Apple Silicon, có Command Line Tools (không cần Xcode).

```bash
xcode-select --install          # bỏ qua nếu máy đã có
git clone https://github.com/TuanLam02/viettype.git
cd viettype
./scripts/create-signing-identity.sh   # chỉ chạy một lần trên mỗi máy
./scripts/install.sh
```

Script sẽ chạy bộ kiểm thử, build, cài vào `/Applications/VietType.app` rồi mở app. Sau đó:

1. Thoát các bộ gõ tiếng Việt khác (GoTiengViet, EVKey, OpenKey, UniKey…) để không bị thêm dấu hai lần.
2. Vào **System Settings → Privacy & Security → Accessibility**, bật **VietType**.
3. Trong menu của VietType, bật **Khởi động cùng máy**.

## Cập nhật

```bash
git pull
./scripts/install.sh
```

`create-signing-identity.sh` tạo một chứng chỉ ký riêng trong Keychain đăng nhập bằng công cụ có sẵn của macOS. Nhờ chứng chỉ cố định này, quyền Accessibility được giữ qua các lần build lại. Nếu bỏ qua bước đó, app chỉ được ký tạm (ad-hoc) và **mỗi lần build lại** phải vào Accessibility xoá VietType cũ bằng nút **−** rồi bật lại.

## Cách gõ

Telex: `s f r x j` = sắc, huyền, hỏi, ngã, nặng; `z` = xoá dấu; `aa ee oo` = â ê ô; `aw ow uw` = ă ơ ư; `dd` = đ; gõ lặp phím để huỷ (`ass` → `as`). Có thể gõ dấu ở cuối từ (`vietej` → `việt`). Từ không phải tiếng Việt (`class`, `windows`) được giữ nguyên.

`thuowr` → `thuở` (gõ thêm `w`: `thưở`). `ww` giữ nguyên `ww`, nên gõ `www.` vẫn đúng.

Gõ xong một từ rồi cách ra, xoá ngược về sát cuối từ đó thì sửa dấu tiếp được (`xin chao`, dấu cách, xoá, `f` → `xin chào`). Chỉ nhớ từ gần nhất; bấm chuột, mũi tên, Enter hoặc đổi app thì quên.

Kiểu đặt dấu mặc định là `òa, úy`; đổi sang `oà, uý` trong menu.

## Cấu trúc

- `Sources/VietEngine`: bộ xử lý Telex và kiểm tra chính tả, Swift thuần.
- `Sources/VietType`: app thanh menu, bắt phím (CGEventTap) và gửi chữ đã thêm dấu.
- `Sources/EngineChecks`: bộ kiểm thử engine, chạy bằng `swift run EngineChecks`.
