# Gõ Việt

Bộ gõ tiếng Việt Telex cho macOS, gọn nhẹ, chạy trên thanh menu.

- **Telex** đầy đủ: `aa ee oo aw ow uw w dd`, dấu `s f r x j`, xoá dấu `z`, gõ dấu sau (`nhana` → nhân, `nguoiwf` → người), gõ lặp để huỷ (`ass` → as).
- **Unicode dựng sẵn** hoặc **Unicode tổ hợp**.
- **Tự nhận ra tiếng Anh**: gõ `research`, `keyboard`, `email`… không bị thêm dấu.
- **⌘⇧** (hoặc ⌃⇧) để chuyển **V** (tiếng Việt) / **E** (tiếng Anh).
- **Bàn phím Nhật (JIS)**: gõ phím ký hiệu như Mac kiểu Mỹ, phím 英数 / かな thành phím cách. Không cần Karabiner. Bật/tắt bằng công tắc trong menu: khi bật, app tự thêm và chọn bố cục **ABC (JIS kiểu Mỹ)** nên gõ đúng cả trong ô mật khẩu; gõ qua Screen Sharing cũng đúng.

## Cài đặt

1. Tải **[GoViet.zip](https://github.com/tonymartech/goviet/releases/latest/download/GoViet.zip)**, giải nén, kéo **GoViet.app** vào thư mục **Applications**.
2. Mở GoViet. Lần đầu macOS sẽ chặn vì app chưa được Apple công chứng: vào **System Settings → Privacy & Security**, kéo xuống, bấm **Open Anyway**.
3. Cấp quyền **Accessibility** khi được hỏi: **System Settings → Privacy & Security → Accessibility**, bật **GoViet**. Chữ **V** trên thanh menu hiện lên là gõ được.

Muốn mở cùng máy: bấm chữ V/E trên thanh menu → **Khởi động cùng máy**.

Yêu cầu macOS 13 trở lên, chạy cả chip Apple lẫn Intel.

## Lưu ý

- Khi con trỏ ở ô mật khẩu, macOS bật Secure Input và chặn mọi bộ gõ (biểu tượng có ổ khoá). Rời ô mật khẩu là gõ lại được; nếu Chrome giữ chặn, đóng tab đăng nhập hoặc thoát Chrome.
- Từ tiếng Anh ngắn trùng âm tiết Việt (`this` → thí) thì gõ đôi phím dấu (`thiss`) hoặc chuyển sang E.

## Tự build

```bash
./build.sh          # test + build + cài vào /Applications
./build.sh release  # đóng gói build/GoViet.zip
```
