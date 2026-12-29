# Quy tắc vẽ

Rút gọn và dịch từ mục `rules` và `style` của [reqwise-figma-mcp](https://github.com/hoangpm96/reqwise-figma-mcp) 0.3.0, giấy phép MIT ở cuối tệp.
Đây là điểm khởi đầu khi app chưa có quy ước. Phong cách đang có của Sumhy luôn thắng.

## Vì sao bản vẽ trông đơ

1. **Phẳng.** Nền, thẻ và nút cần ba độ sáng khác nhau. Thứ nổi lên phải có độ sâu.
2. **Mọi thứ cùng một giọng.** Phân cấp bằng cỡ, độ đậm và màu cùng lúc, không chỉ đổi cỡ.
3. **Khoảng cách đều tăm tắp.** Trong một nhóm phải gần hơn giữa các nhóm.
4. **Chật.** Bắt đầu bằng thừa chỗ trống rồi bớt dần.
5. **Màu chết.** Tránh đen tuyền và xám vô sắc. Xám ngả theo màu chính.
6. **Giãn dòng một cỡ.** Chữ càng to, dòng càng sát.
7. **Căn giữa tất cả.** Nội dung để đọc căn trái. Chỉ căn giữa tiêu đề ngắn, thẻ từ và màn kết quả.

## Thang

Mọi số lấy từ thang. Phân vân giữa 13 và 15 nghĩa là chọn 12, 14 hoặc 16.

| Loại | Giá trị |
|---|---|
| Khoảng cách | 4, 8, 12, 16, 24, 32, 40, 48, 64 |
| Đệm trong thẻ | 16 đến 24, không bao giờ dưới 12 |
| Bo góc | góc ngoài = góc trong + phần đệm |
| Vùng chạm | từ 44 |

| Vai trò | Cỡ | Giãn dòng |
|---|---|---|
| Số lớn | 48 | 1.08 |
| Tiêu đề | 32 | 1.2 |
| Tiêu đề phần | 24 | 1.25 |
| Tiêu đề nhỏ | 20 | 1.4 |
| Nội dung lớn | 18 | 1.55 |
| Nội dung | 16 | 1.5 |
| Nhãn | 14 | 1.43 |
| Chú thích | 12 | 1.33 |

Mỗi màn dùng 3 đến 4 kiểu chữ.

## Bóng và lớp phủ

- Bóng nhiều lớp, nhạt, ngả theo màu chữ, cùng một nguồn sáng từ trên. Không dùng bóng đen đậm một lớp.
- Ba bậc là đủ: phẳng, thẻ, lớp nổi. Dòng trong danh sách chỉ dùng vạch chia.
- Không làm tối màn bằng khung mờ bọc nội dung, vì nội dung bên trong mờ theo. Dùng một lớp phủ riêng.
- Đúng, sai và chờ luôn có chữ hoặc biểu tượng kèm màu. Không dùng emoji thay biểu tượng. Mỗi màn một nút chính.

## Khi vẽ bằng Figma

- Chốt luồng trước bằng `figma_diagram` loại `userflow`: nó báo câu hỏi chỉ có một lối ra, ngõ cụt và màn không ai tới được.
- Đặt màu và số thành biến có đủ hai chế độ sáng, tối (`setupTokens`), rồi gọi theo tên thay vì lặp lại mã màu.
- Chữ nhiều dòng tạo với `wrap: true`. Căn chữ bằng `textAlignHorizontal`, còn `align` là dời cả khung.
- Khung bọc không có màu nền thì để trong suốt.
- Đọc `warnings` sau mỗi lần vẽ, rồi chạy `layout_audit`: tràn khung, bị cắt, chữ bị cụt, bo góc lệch, tương phản. Sửa theo số liệu, ảnh chỉ để xem lần cuối.
- Tìm biểu tượng bằng `searchIcons` trước khi `loadIcon`.

## Giấy phép

```
MIT License

Copyright (c) 2026 Hoang Phan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
