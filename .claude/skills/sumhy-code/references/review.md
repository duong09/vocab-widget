# Review

Đọc cả `git diff`, rồi xét theo thứ tự này. Lỗi tìm được phải kèm tệp, dòng và cách nó xảy ra với người dùng.

1. **Đúng:** làm đúng điều được yêu cầu? Các trường hợp: ngày đầu chưa có dữ liệu, học hết từ, qua nửa đêm, đổi múi giờ, bấm hai lần nhanh.
2. **Tiến độ:** có đường nào ghi đè, mất, hoặc gộp sai dữ liệu học không? Tệp của bản trước có đọc được không?
3. **Phần khác:** app, widget, khung, thông báo và máy thứ hai cùng dùng dữ liệu này. Chỗ nào chưa đổi theo?
4. **An toàn:** soát theo `an-toan.md`.
5. **Giao diện:** nền sáng và tối, chữ dài, máy nhỏ, mất mạng, bị từ chối quyền.
6. **Gọn:** có đoạn nào bỏ được mà vẫn đúng không? Có trùng với thứ đã có không?

| Mức | Nghĩa | Xử lý |
|---|---|---|
| Chặn | Mất tiến độ, lộ khóa, app văng, sai luật học | Sửa trước khi đẩy |
| Nên sửa | Sai ở trường hợp hiếm, giao diện vỡ | Sửa trong bản này, hoặc nói rõ lý do để lại |
| Ghi nhận | Có từ trước, ngoài phạm vi | Báo, không tự sửa |

Không tìm thấy lỗi thì nói đã xét những gì. Không dựng lỗi cho đủ mục.
