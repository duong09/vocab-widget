# Swift, giao diện và widget

## Biên dịch

- Hỗ trợ từ iOS 17. API mới hơn phải có `if #available` và nhánh thay thế dùng được trên iPhone 13.
- `Widget` chỉ thấy `Shared`. Mã widget không gọi được thứ nằm trong `App`.
- `Info.plist` và project Xcode sinh từ `project.yml`. Quyền mới (micro, thông báo…) khai báo ở đó.
- Đổi giao diện từ luồng chính. Đọc tệp lớn, thu âm và chạy model âm ở luồng nền.

## Giao diện

- Màu lấy theo tên trong `Shared/Theme.swift`. Màu mới khai báo ở đó với đủ hai giá trị sáng và tối.
- Mảng kính: `.glass()`. Nút trên kính và danh sách rất dài: `.pane()`. Không gọi thẳng `glassEffect` ngoài `App/Glass.swift`,
  vì bản sáng và iOS cũ cần cách vẽ khác.
- `ScrollView` có thẻ kính sát mép: thêm `.shadowRoom()`, nếu không bóng bị cắt vuông.
- Dùng lại `GoldButton`, `QuietButton`, `panel()`, `night()`, `TabHeader` trước khi viết thành phần mới.
- Mỗi màn có đủ các trạng thái: đang tải, trống, lỗi, mất mạng, chưa có khóa AI.
- Vùng bấm tối thiểu 44 điểm. Nút chỉ có biểu tượng cần `accessibilityLabel`.
- `Shots` nằm trong `#if DEBUG`. Trạng thái giả cho ảnh chụp không được chạm tới bản phát hành.

## Widget và khung

- Widget không chạy liên tục: mọi mốc phải nằm sẵn trong timeline (hiện là 72 mục) và lấy từ lõi.
- Nút của widget và khung cần máy đã mở khóa. Trả lời khi máy còn khóa thì dùng nút của thông báo (`App/Quiz.swift`).
- Khung kết thúc sau 8 giờ, cao tối đa 160. Nền vẽ bằng hình, không dùng ảnh lớn.
- Tên App Group và mã app lấy lúc chạy, không viết cứng.
- Ảnh máy giả lập không chứng minh được nút trên Màn hình khóa, độ trễ và âm thanh. Ghi các mục này vào "chưa kiểm".

## Chữ trong app

Tiếng Việt đời thường, ngắn, nói việc cần làm. Tránh thuật ngữ như "token", "đồng bộ thất bại 409". Áp dụng cả cho câu AI viết ra.
