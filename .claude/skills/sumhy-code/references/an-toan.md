# An toàn

Repo và mọi bản phát hành đều công khai. Coi như người lạ đọc được từng dòng mã và mở được IPA.

## Bí mật

- `App/GoogleService-Info.plist` chứa khóa Firebase dành cho app, được phép công khai vì quyền nằm ở luật Firestore. Mọi khóa khác thì không.
- Khóa Gemini là của người dùng: chỉ lưu Keychain, gửi bằng header `x-goog-api-key`, không đặt trong URL, không vào nhật ký hay tệp sao lưu.
- Mã đăng nhập lưu Keychain. Mật khẩu không lưu, không ghi nhật ký.
- Mục Keychain mới dùng loại `…ThisDeviceOnly` để không theo bản sao lưu sang máy khác.
- Lỡ đẩy khóa lên thì xóa commit là không đủ: báo người dùng thu hồi khóa ngay.

## Tài khoản và đồng bộ

- Lời báo gửi thư đặt lại mật khẩu giống nhau dù email có tồn tại hay không.
- Đăng nhập Google giữ PKCE và kiểm `state`.
- Ghi lên Firestore phải kèm điều kiện `updateTime`. Máy chủ báo lệch bản thì đọc lại, gộp, ghi lại. Không ghi đè mù.
- Không gộp tiến độ của hai tài khoản khi người dùng chưa chọn.
- Đổi dữ liệu trên Firestore thì đối chiếu `firestore.rules`. Tệp này ở thư mục của dự án, người dùng tự dán và bấm phát hành, nên luật
  mới phải được đăng trước khi giao bản app cần nó.

## Dữ liệu từ ngoài

- Kết quả AI, tệp sao lưu và dữ liệu từ máy khác đều phải qua lõi kiểm (`talk::check`, `sync::open`) trước khi dùng.
- Giới hạn độ dài thứ gửi cho AI. Không gửi email hay tiến độ của người học.
- Bản ghi âm chấm ngay trên máy rồi xóa.
- Xin quyền micro, thông báo đúng lúc cần, và app vẫn dùng được khi bị từ chối.
