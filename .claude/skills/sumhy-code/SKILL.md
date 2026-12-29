---
name: sumhy-code
description: >-
  Quy trình viết, sửa và review mã của Sumhy (app iPhone học cụm từ: SwiftUI, widget, Live Activity, lõi Rust):
  định vị, thiết kế ngắn, code, kiểm bằng máy, review, báo cáo có bằng chứng. Dùng cho mọi việc đụng tới App, Shared,
  Widget, core, tools hoặc .github: thêm tính năng, sửa lỗi, dọn mã, soát trước khi commit, kể cả khi người dùng chỉ nói
  "sửa giúp", "làm luôn", "thêm nút này". Không dùng cho việc chỉ sửa dữ liệu học (sumhy-noi-dung) hoặc chỉ vẽ màn hình (thiet-ke-giao-dien).
---

# sumhy-code

Người dùng cài app lên iPhone thật và học bằng nó mỗi ngày. Hai thứ không làm lại được là tiến độ học và một lượt build
hỏng (60 đến 95 phút trên máy Mac của GitHub). Các bước dưới đây tồn tại để giữ hai thứ đó.

## Nguyên tắc

1. **Tiến độ học là thứ quý nhất.** Đọc lỗi thì dừng, không ghi đè. Không đổi mã cụm từ. Trường mới phải đọc được tệp cũ.
2. **Sửa từ bản mới nhất.** Nhiều luồng cùng sửa `app-thu-1`. Fetch trước khi bắt đầu và ngay trước khi đẩy.
3. **Phạm vi hẹp.** Thấy lỗi ngoài việc đang làm thì báo, không tự sửa. Không đổi luật học (mốc ôn, số lần đúng, số từ mỗi
   ngày) khi chưa được yêu cầu.
4. **Bằng chứng thay lời khẳng định.** Mỗi chữ "đạt" đi kèm lệnh đã chạy. Máy ảo Linux không biên dịch được Swift, nên mã
   Swift chưa qua GitHub Actions là "chưa biên dịch". Chưa mở ảnh thì ghi "chưa xem ảnh".
5. **Không giả kết quả.** Không nới ngưỡng, không bỏ bài kiểm, không chèn dữ liệu mẫu vào luồng thật để cho qua.

## Bước 0. Định vị

- `git fetch origin '+refs/heads/*:refs/remotes/origin/*'` rồi đứng trên `app-thu-1` mới nhất. Bản clone mặc định chỉ có `main`.
- `git status --short` và ghi lại commit gốc. Thay đổi không phải của mình thì để yên.
- Đọc tệp sẽ sửa, nơi gọi nó, và một tệp cùng loại để theo cách viết đang có.
- Đọc mục khớp với việc trong [loi-da-gap.md](references/loi-da-gap.md).

| Thư mục | Vai trò |
|---|---|
| `core/src` | Toàn bộ luật học, chấm điểm, đồng bộ. Không đọc giờ, không gọi mạng |
| `Shared` | Mã dùng chung app và widget: gọi lõi, kiểu dữ liệu, màu, nút của widget |
| `App` | Màn hình, giọng đọc, thu âm, AI, tài khoản |
| `Widget` | Widget và khung Live Activity. Chỉ biên dịch cùng `Shared` |
| `tools`, `.github` | Sinh dữ liệu, build, chụp ảnh |

## Bước 1. Thiết kế ngắn

| Cỡ | Dấu hiệu | Cần có trước khi code |
|---|---|---|
| Nhỏ | Một hai tệp, không đổi dữ liệu lưu | Hai ba dòng kế hoạch |
| Vừa | Nhiều tệp, thêm lệnh lõi, đổi một màn | Kế hoạch theo tầng, chỗ bị ảnh hưởng, cách kiểm |
| Lớn | Màn mới, đổi `State`, đồng bộ, đăng nhập, luật học, widget | Trình tác động và **chờ người dùng đồng ý** |

Màn mới hoặc đổi bố cục: dùng `thiet-ke-giao-dien`, gửi ảnh thiết kế và chờ duyệt rồi mới viết SwiftUI.

Với cỡ vừa và lớn, trả lời đủ các câu: có đổi `state.json` không; máy còn chạy bản cũ đồng bộ với bản mới thì sao; widget và khung
đang chạy có đọc được dữ liệu mới không; có đổi `firestore.rules` không; có luồng nào khác đang sửa cùng tệp không.

## Bước 2. Code

Đọc tệp khớp với phần đang sửa:

- `core/src`, `Shared/Core.swift` → [rust-va-dong-bo.md](references/rust-va-dong-bo.md)
- `App`, `Shared`, `Widget` → [swift-va-widget.md](references/swift-va-widget.md)
- Tài khoản, khóa AI, mạng, sao lưu, quyền máy → [an-toan.md](references/an-toan.md)

Áp cho mọi thay đổi:

1. Luật nằm ở lõi Rust, Swift chỉ hiện và gọi lệnh. Nhờ vậy app và widget luôn cho cùng kết quả và luật có bài kiểm.
2. Thoát sớm thay vì lồng `if`. Hàm làm một việc. Điều kiện viết gọn.
3. Tên tiếng Anh ngắn theo cách của tệp. Chú thích tiếng Việt, chỉ giải thích vì sao.
4. Không nuốt lỗi. Người dùng thấy câu tiếng Việt nói rõ chuyện gì và làm gì tiếp, không thấy mã lỗi thô.
5. Không thêm thư viện khi chưa hỏi. Lõi chỉ dùng `serde`, `serde_json`; app gọi Firebase bằng REST, không dùng SDK.
6. Không chạy `cargo fmt`: mã hiện tại không theo rustfmt, chạy vào thì diff phủ cả repo.
7. Không để lại mã bị chú thích, hàm không ai gọi, tệp nháp.

## Bước 3. Kiểm bằng máy

Bốn lệnh độc lập, chạy song song được, lâu nhất khoảng một phút:

```bash
cargo test --manifest-path core/Cargo.toml
cargo clippy --manifest-path core/Cargo.toml     # không tăng số cảnh báo so với commit gốc
node tools/content.mjs check
node .claude/skills/sumhy-code/scripts/diff-check.mjs --base origin/app-thu-1
```

- `cargo test` có thể sinh `core/state.json` và `core/state.lock`. Xóa trước khi commit.
- Hành vi mới của lõi cần bài kiểm. Lệnh mới phải được gọi qua `call()`, không chỉ gọi hàm bên trong.
- Sửa lỗi thì viết bài kiểm hỏng trước, rồi sửa cho đạt.
- `diff-check`: sửa hết `FAIL`. Mỗi `REVIEW` phải đọc mã quanh dòng đó rồi ghi kết luận.
- Màn hoặc trạng thái mới: thêm `case` trong `enum Shots` (`App/OtherTabs.swift`) và dòng `shot`, `light` trong `tools/shots.sh`.
- Mã Swift: đọc lại từng dòng gọi API hệ thống, xem hàm có `throws` hay `async` không, và API có từ iOS 17 không.

## Bước 4. Review

Đọc lại toàn bộ `git diff` theo [review.md](references/review.md). Nếu người dùng chỉ nhờ review thì chạy bước 0, 3, 4 rồi báo,
không sửa.

## Bước 5. Đẩy và build

Theo `sumhy-build`. Có thay đổi Swift thì việc chưa xong khi build chưa xanh và chưa xem ảnh.

## Bước 6. Báo cáo

Mở đầu bằng kết quả và liên kết cài. Viết như nói với người dùng app, không kể quá trình.

```
Bản <số> đã xong: <người dùng làm được gì mới>. Cài tại <liên kết>, cài đè lên bản cũ.
Ảnh hưởng: <màn hoặc phần có sẵn bị đổi, hoặc "không đổi phần nào khác">.
Đã kiểm: <số bài kiểm lõi>, build <run>, đã xem ảnh <màn>.
Chưa kiểm: <việc chỉ thử được trên iPhone thật, ví dụ nút trên Màn hình khóa, nghe giọng, thông báo>.
```

Gặp lỗi mới đáng nhớ thì thêm một mục vào `references/loi-da-gap.md` trong cùng commit.
