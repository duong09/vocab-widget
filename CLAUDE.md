# Sumhy

App iPhone học cụm từ tiếng Anh cho người Việt: SwiftUI, widget, khung Live Activity và lõi Rust.
Người dùng đọc tiếng Việt: chữ trong app, chú thích trong mã, tên commit và báo cáo đều viết tiếng Việt.

## Chọn skill trước khi làm

Mỗi lần nhận việc, xem bảng này rồi nạp **mọi** skill khớp trước khi sửa dòng đầu tiên. Việc đổi hướng giữa chừng thì xem lại bảng.
Skill không có trong danh sách của phiên thì đọc thẳng `.claude/skills/<tên>/SKILL.md`.

| Việc | Skill |
|---|---|
| Viết, sửa hoặc review mã Swift, Rust, script, workflow | `sumhy-code` |
| Vẽ hoặc đổi màn hình, widget, khung Live Activity, màu, chữ, bố cục | `thiet-ke-giao-dien` |
| Thêm hoặc sửa cụm từ, câu, phiên âm, bài đọc, đề thi, hội thoại | `sumhy-noi-dung` |
| Commit, đẩy mã, xem build, giao bản cài | `sumhy-build` |

Nhiều việc cần hơn một skill, đi theo thứ tự:

- Màn mới: `thiet-ke-giao-dien` → người dùng duyệt ảnh → `sumhy-code` → `sumhy-build`.
- Sửa lỗi: `sumhy-code` → `sumhy-build`.
- Chủ đề mới: `sumhy-noi-dung` → `sumhy-code` cho phần chọn chủ đề → `sumhy-build`.

Báo cáo cuối việc ghi một dòng các skill đã dùng.

## Luôn đúng

- Repo này công khai. Không đưa vào: khóa riêng, email cá nhân, đường dẫn trên máy cá nhân, tên hệ thống hay tài liệu của công ty.
- Nhánh phát hành là `app-thu-1`. Nhánh `main` chỉ giữ bản thử đầu tiên, không lấy làm gốc.
