# Lỗi đã gặp ở Sumhy

Mỗi mục là một lỗi có thật. Đọc nhóm khớp với việc đang làm.

## Lõi

**L1. Hai lệnh trùng tên, lệnh cũ chết lặng lẽ.**
Đã gặp (0.24): thêm lệnh `"quiz"` cho thông báo ở `match` ngoài của `run()`, che lệnh `"quiz"` của bài kiểm tra cấp nằm ở `match` trong.
Trình biên dịch không báo, cả 101 bài kiểm vẫn đạt, bài kiểm tra cấp thì không còn câu hỏi nào.
Làm: tìm tên trong cả `lib.rs` trước khi đặt. Mỗi lệnh có một bài kiểm gọi qua `call()`. `diff-check` bắt lỗi này.

**L2. Tệp trạng thái lọt vào commit.**
Đã gặp (0.24): `core/state.json`, `core/state.lock` do `cargo test` sinh ra, bị `git add -A` cuốn theo.
Làm: `git add` từng tệp, xem `git status --short` trước khi commit.

**L3. Tự đổi luật học.**
Đã gặp: đổi "đúng 3 lần liên tiếp trong ngày" trên widget thành "tổng cộng 3 lần", rồi phải trả lại luật cũ.
Làm: luật học là quyết định của người dùng. Có ý tốt hơn thì hỏi.

**L4. Hạ mức nhớ trên máy, đồng bộ lại trả về mức cũ.**
Gộp tiến độ giữ mức cao hơn, nên chỉ hạ `class` thì bản cũ trên mạng sẽ thắng ở lần gộp sau, kể cả khi chỉ dùng một máy.
Làm: chỗ nào hạ mức nhớ thì tăng `falls` cùng lúc. `join_progress` xét `falls` trước `class`.

## Swift và widget

**S1. Lỗi biên dịch chỉ lộ trên GitHub.**
Đã gặp (0.24): `center.add(request)` không có `try await`, mất một lượt build.
Làm: hàm `async throws` gọi từ hàm thường thì dùng bản có `withCompletionHandler`, hoặc bọc `Task` và xử lý lỗi.

**S2. Nút trên Màn hình khóa đòi mở khóa.**
Nút của widget và Live Activity chỉ chạy sau khi mở khóa. Nút trong thông báo thì trả lời được khi máy còn khóa.
Làm: chọn đúng chỗ đặt nút, nói rõ giới hạn này, không hứa là "bấm được ngay".

**S3. Khung biến mất hoặc không mở.**
iOS tự kết thúc khung sau 8 giờ và giới hạn chiều cao 160. Ảnh nền quá cỡ có thể làm khung không mở, nên nền là hình vẽ bằng mã.

**S4. Khung đang chạy giữ dữ liệu cũ.**
Trường mới trong `Card` hoặc `Entry` mà bắt buộc thì khung của bản cũ giải mã hỏng.
Làm: trường mới phải là `Optional`.

**S5. Dữ liệu chung không thấy ở widget.**
Công cụ cài IPA gắn thêm mã nhóm vào App Group và mã app. Viết cứng các tên này thì app và widget đọc hai chỗ khác nhau.
Làm: dùng cách tìm tên lúc chạy trong `Shared/Core.swift`.

**S6. Khung to lệch cụm với widget.**
Đã gặp (0.34): widget có lịch 72 mục, còn khung chỉ giữ hai cụm và không tự đổi tiếp khi app không chạy, nên lệch từ lượt thứ ba.
Làm: khung ghi nội dung đang giữ vào `BoardNote`, widget hiện theo tệp đó. Đổi dữ liệu thì gọi `Board.refresh`, không gọi thẳng `reloadAllTimelines`.

## Giao diện

**G1. Kính ở nền sáng thành mảng trắng đục, chữ phụ mờ, bóng bị cắt vuông góc.**
Làm: dùng `.glass()`, `.pane()`, `.shadowRoom()` và màu trong `Theme.swift`. Xem ảnh của cả nền sáng lẫn nền tối.

**G2. Chữ vỡ khi nội dung dài.**
Đã gặp: nghĩa tiếng Việt bị cắt, phiên âm gãy giữa chữ, cụm từ xuống dòng vì nút chiếm chỗ.
Làm: thử với cụm, nghĩa và phiên âm dài nhất trong dữ liệu, trên cả widget nhỏ nhất.

**G3. Báo đẹp khi chưa xem ảnh.**
Làm: mở ảnh trong `ci-out/shots` đúng commit, rồi mới nói về giao diện.

## Build và phối hợp

**B1. Đọc kết quả của lượt khác.** Nhánh `ci-out` bị ghi đè bởi lượt chạy xong sau cùng của mọi nhánh.
Làm: so mã commit trong `status.txt` trước khi đọc.

**B2. Đẩy commit rỗng để chạy lại build.** Hết máy Mac thì chạy lại lượt hỏng, xem `sumhy-build`.

**B3. Hai luồng đụng nhau.** Cùng sửa `lib.rs`, `VocabApp.swift`, `OtherTabs.swift`, `shots.sh`, `project.yml` hoặc cùng lấy một số bản.
Làm: báo luồng kia trước khi đẩy, làm trên nhánh riêng, thống nhất số bản.

**B4. Đổi mã app.** Đổi bundle id (0.14) làm iOS coi là app khác, tiến độ chỉ chuyển được bằng tệp sao lưu.
Làm: không đổi. Luôn dặn cài đè, không xóa bản cũ.

**B5. Nới giới hạn cho xanh.** Bước chấm giọng từng quá 10 phút: đã tăng thời gian chờ, giữ nguyên ngưỡng đạt.
Làm: phân biệt "máy chậm" với "kết quả kém". Chỉ được nới cái thứ nhất.
