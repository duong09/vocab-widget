# Nhật ký thay đổi

Mỗi bản giao cho người dùng có một mục, bản mới ở trên. Ngày theo giờ Việt Nam. Bản có liên kết là bản cài được.
Các bản trước 0.23 xem trong lịch sử commit của nhánh `app-thu-1`.

## [0.38] - 2026-12-31

### Đổi

- Đến hạn ôn lại hỏi xen kẽ khoảng năm cụm một lượt, không còn hỏi một cụm ba lần liền. Cụm sai được hỏi lại sau hai câu khác. Cuối lượt có danh sách cụm vừa ôn và ngày hỏi lại.

### Sửa

- Cụm bị quên lúc đến hạn lùi một mốc và được hỏi lại sau 1 đến 3 ngày. Trước đây cụm vừa quên vẫn lên mốc, có khi hơn một tháng sau mới hỏi lại. Áp dụng cho cả widget và thông báo. Lịch của các cụm đang chờ không đổi.

## [0.37] - 2026-12-31

### Sửa

- Khung to ở Màn hình khóa hỏi lại được: khi đang bật hỏi, khung hiện câu hỏi với bốn đáp án. Máy còn khóa thì iPhone vẫn bắt mở khóa rồi mới nhận đáp án.
- Chữ trong khung to hiện đủ, đáp án dài không còn bị cắt thành "…". Câu dịch của câu ví dụ cũng hiện được ở nhiều cụm hơn.

## [0.36] - 2026-12-30

### Sửa

- Khung to ở Màn hình khóa luôn hiện sẵn nghĩa, không còn nút đáp án và công tắc hỏi, nên không phải bấm rồi bị quét mặt. Câu hỏi vẫn có ở widget Màn hình chính và ở thông báo.

## [0.35] - 2026-12-30

### Sửa

- Khung to ở Màn hình khóa và widget hiện cùng một cụm. Khi bật khung, widget chờ theo khung nên đổi cụm thưa hơn; tắt khung thì widget lại tự đổi đều.
- Khung to và widget cỡ vừa có thêm câu dịch của câu ví dụ khi còn chỗ.

## [0.34] - 2026-12-30

### Thêm

- Flashcard đọc cụm khi lật thẻ, có nút Nghe mẫu, Nghe chậm và Nghe câu ví dụ.
- Giọng đọc mới đọc được cả tên riêng, chữ lạ, số và ký hiệu.

### Sửa

- Flashcard lật qua lại được giữa mặt hình và mặt chữ.
- Mọi chỗ nghe mẫu và luyện phát âm chỉ dùng giọng đọc mới. Bỏ lựa chọn Giọng của iPhone; ai đang chọn giọng đó thì chuyển sang giọng nữ, đổi được trong Cài đặt.

## [0.33] - 2026-12-30

### Thêm

- Thêm 378 tranh, phần lớn cho cụm khó bậc C1 và C2, tổng cộng 1164 cụm có hình.

## [0.32] - 2026-12-29

### Thêm

- Thêm 465 tranh cho flashcard và bài học, tổng cộng 786 cụm có hình.

### Sửa

- Vòng chọn cụm tự cuộn tới lời báo sau khi trả lời, không phải kéo tay mới thấy hết tranh.

## [0.31] - 2026-12-29

### Thêm

- Từ bạn tự thêm được vẽ hình riêng, hiện trong thẻ, bài học và flashcard. Hình lưu trên iPhone. Cần tài khoản Cloudflare miễn phí, nhập ở Cài đặt, mục Tự vẽ hình cho từ mới.
- Thẻ của từ tự thêm có nút Vẽ hình khác.

## [0.30] - 2026-12-29

### Thêm

- Bài học: vòng chọn cụm hiện tranh sau khi trả lời, vòng phát âm hiện tranh của cụm.

### Sửa

- Đố hình: thẻ nào cũng có hình. Bộ ít tranh thì app lấy thêm cụm có tranh ở ngoài bộ cho đủ 10 thẻ và ghi rõ đã thêm mấy cụm.

## [0.29] - 2026-12-29

### Đổi

- Đo vốn từ dùng câu hỏi trắc nghiệm: mỗi từ bốn nghĩa và nút Không biết, mất khoảng 5 phút thay vì 3 phút.
- Kết quả đo trừ phần đoán trúng. Đoán sai quá nhiều thì app không tính và giữ kết quả cũ.

### Thêm

- Xem lại các từ chọn sai kèm nghĩa đúng sau khi đo.

## [0.28] - 2026-12-29

Gồm cả phần của 0.26, vì 0.26 không phát hành riêng.

### Thêm

- Flashcard có tranh, hai kiểu Đố hình và Tự nhớ, bốn bộ thẻ: Cụm hôm nay, Đến hạn ôn, Hay quên, Bộ của tôi. Flashcard không đổi lịch ôn.
- 321 tranh minh họa cho cụm từ.

### Đổi

- Học theo nhóm tối đa ba cụm, các vòng đan xen: chọn cụm, điền vào câu, tự nhớ cả cụm, phát âm. Vòng sai được hỏi lại sau.
- Đáp án sai là những cụm dễ nhầm, và phần lớn phải tự gõ. Sai đúng một chữ cái thì được sửa, không tính là quên.

### Sửa

- Chữ của đáp án vẫn rõ sau khi trả lời, chỉ gạch chân đúng từ gõ sai.

## [0.27] - 2026-12-29

### Thêm

- Góp ý phát âm nói rõ bạn đọc thành âm gì, hoặc bỏ mất âm cuối, kèm cách sửa.
- Góp ý nhấn nhá so với giọng mẫu: trọng âm, từ cần nhấn, từ đọc lướt, lên xuống giọng cuối câu. Có hình đường giọng của bạn cạnh giọng mẫu.
- Đã đạt mà còn chỗ nên sửa thì app vẫn góp ý. Áp dụng cho bài học, Luyện nói và Thử thách phát âm.

## [0.25] - 2026-12-29

### Thêm

- Thử thách phát âm trong mục Luyện nói: tự nói trước rồi mới nghe mẫu, từ 80 điểm là đạt và chuỗi tăng 1.
- Mỗi chặng 5 cụm có một lần nói lại, từ chặng 3 nói cả câu. Chuỗi và kỷ lục chỉ nằm trên máy, đổi người học thì xóa.

## [0.24.1] - 2026-12-29

### Sửa

- Bài kiểm tra cấp có câu hỏi trở lại. Lỗi do bản 0.24 đặt hai lệnh trùng tên.

## [0.24] - 2026-12-29

### Thêm

- Hỏi bằng thông báo ở Màn hình khóa, trả lời ngay khi máy đang khóa, không cần quét mặt. Mỗi lúc chỉ có một câu, ban đêm không hỏi.
- Bật tắt và chọn nhịp hỏi 15 phút, 30 phút, 1 giờ hoặc 2 giờ trong thẻ Widget. Chỉ dùng được ở chế độ Kiểm tra trước.

## [0.23] - 2026-12-29

### Sửa

- Bóng của khung kính không còn bị cắt vuông góc.
- Chữ phụ trong Cài đặt đậm hơn, dễ đọc hơn.

[0.34]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-88
[0.33]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-87
[0.32]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-86
[0.31]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-84
[0.30]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-82
[0.29]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-81
[0.28]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-79
[0.27]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-78
[0.25]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-73
[0.24.1]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-72
[0.24]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-70
[0.23]: https://github.com/duong09/vocab-widget/releases/tag/ban-thu-67
