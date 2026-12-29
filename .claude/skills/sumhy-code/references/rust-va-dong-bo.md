# Lõi Rust và đồng bộ

## Đường đi của một lệnh

Swift gửi JSON `{op, dir, now, tz, …}` qua `vocab_call`. `call()` khóa tệp, đọc `state.json`, chạy `run()`, đóng dấu giờ sửa
(`sync::stamp`), rồi lưu qua tệp tạm. App và widget là hai tiến trình cùng ghi một tệp, nên không được bỏ khóa hay ghi thẳng.

- `run()` có hai `match` lồng nhau: nhánh ngoài được đổi trạng thái, nhánh trong (`other =>`) chỉ đọc. Lệnh mới đặt đúng nhánh, tên
  không trùng ở cả hai.
- Lệnh đổi trạng thái phải trả `changed = true`, nếu không thì không được lưu.
- Lõi không đọc giờ máy. Dùng `Clock` để bài kiểm chạy được với giờ bất kỳ.
- Đọc `state.json` lỗi thì trả `error` và dừng. Coi như trạng thái trống rồi lưu tiếp là mất sạch tiến độ.
- Hàm `extern "C"` mới: khai báo trong `Shared/Bridge.h`, bọc `catch_unwind`, trả bộ nhớ bằng `vocab_free`.
- Không `unwrap()` trên dữ liệu đến từ ngoài (JSON, tệp, máy khác). Chỉ dùng cho dữ liệu đóng gói đã có bài kiểm.

## Thêm một trường vào `State`

Đi hết danh sách này, vì trình biên dịch không nhắc:

1. `State` có `#[serde(default)]`: giá trị mặc định có đúng cho người dùng cũ không?
2. `sync::stamp`: sửa trường này có cần ghi giờ sửa không?
3. `sync::shared`: trường chỉ của máy này (kiểu nền, lựa chọn hiển thị) thì loại ra trước khi gửi.
4. `sync::merge`: hai máy khác nhau thì giữ bên nào?
5. `sync::forget`: xóa ở máy này có bị máy kia trả lại không?
6. `reset` và `adopt` trong `lib.rs`: giữ hay bỏ?
7. Bản app cũ đọc rồi gửi lại sẽ bỏ trường nó không biết. Nếu mất trường đó là mất dữ liệu học thì phải tăng `SCHEMA`
   (`core/src/sync.rs` và `App/Firebase.swift` phải cùng số). Bản cũ sẽ từ chối dữ liệu mới, nên đây là thay đổi cỡ lớn.

Phép gộp phải cho cùng kết quả dù gộp theo thứ tự nào và gộp bao nhiêu lần. Bài kiểm cần có: A gộp B bằng B gộp A, gộp hai lần bằng
gộp một lần, và tệp của bản trước vẫn đọc được.

## Phía Swift

- `Shared/Core.swift` là bản sao kiểu dữ liệu của lõi. Đổi tên khóa JSON thì tìm ở cả `App`, `Shared`, `Widget`.
- Trường mới trong `Card` và `Entry` phải là `Optional`.
- Kiểm tra `error` và `saveError` trong kết quả, đừng coi mọi JSON trả về là thành công.
