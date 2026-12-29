---
name: thiet-ke-giao-dien
description: >-
  Thiết kế hoặc sửa giao diện của Sumhy theo quy tắc của reqwise-figma-mcp và phong cách đang có trong app. Dùng mỗi khi
  cần vẽ, sửa, bổ sung hay rà soát màn hình, widget, khung Live Activity, luồng màn hình, màu và chữ, kể cả khi người dùng
  chỉ nói "thêm màn", "làm giao diện", "vẽ màn hình", "đổi màu", "mockup", và trước khi viết giao diện SwiftUI. Không dùng
  cho sơ đồ kỹ thuật hoặc tài liệu chữ.
---

# thiet-ke-giao-dien

Màn mới phải trông như đã ở trong app từ đầu. Skill này ghép hai nguồn: quy tắc vẽ của công cụ
[reqwise-figma-mcp](https://github.com/hoangpm96/reqwise-figma-mcp) (rút gọn trong [quy-tac-ve.md](references/quy-tac-ve.md)) và
phong cách đang chạy của Sumhy.

## 1. Tìm nguồn trước khi vẽ

Nguồn trên thắng nguồn dưới:

1. Lời người dùng trong việc đang làm.
2. Ảnh mẫu họ gửi. Xem hết, không xem đại diện.
3. Màn hình đang có: ảnh mới nhất trong nhánh `ci-out` thư mục `shots`, và mã trong `App`.
4. Phong cách ở mục 4.
5. Thang mặc định trong `quy-tac-ve.md`.

Không có ảnh mẫu thì tự sáng tạo trong khuôn khổ của các nguồn còn lại. Ảnh của app khác chỉ để học bố cục, luồng, màu và chữ. Không
chép tên, logo, linh vật hay tranh.

## 2. Vẽ ở đâu

Gọi `figma_status` nếu có công cụ `reqwise-figma`.

- **Đã kết nối:** đọc `figma_rules`, rồi `figma_docs` mục `style`, vẽ bằng `figma_write`, kiểm bằng `figma_read` với `op: "layout_audit"`.
- **Chưa kết nối:** vẽ ảnh xem trước bằng HTML hoặc công cụ khác đang có, nói rõ là chưa vẽ vào Figma. Không dừng việc để chờ Figma.

Không bao giờ xin người dùng dán token hay mật khẩu.

## 3. Quy trình

1. **Luồng trước, màn sau.** Liệt kê màn, thứ tự và trạng thái: trống, đang tải, lỗi, thành công, bị khóa, mất mạng, chưa có khóa AI. Mỗi câu hỏi
   có ít nhất hai lối ra và mỗi màn đều có đường thoát. Thiếu thông tin mà đoán được thì đoán, vẽ, rồi ghi chỗ đoán.
2. **Vẽ cả hai nền** sáng và tối, với dữ liệu thật dài nhất: cụm dài, nghĩa 25 ký tự, câu 95 ký tự.
3. **Kiểm** theo mục 6.
4. **Gửi ảnh cho người dùng duyệt** trước khi viết SwiftUI, kèm phần màn đang có nào bị đổi theo. Sửa nhỏ trên màn có sẵn thì không cần chờ.
5. Viết mã theo `sumhy-code`, rồi so ảnh chụp thật với ảnh thiết kế.

## 4. Phong cách Sumhy

Bầu trời đêm và ánh đom đóm vàng, thẻ kính trong nổi trên nền vũ trụ. Bản sáng dùng cùng bố cục trên nền trời sáng.

Mã là bản gốc của phong cách. Đọc các tệp này trước khi vẽ, đừng chép số từ trí nhớ:

| Tệp | Có gì |
|---|---|
| `Shared/Theme.swift` | Mọi màu, mỗi màu có giá trị tối và sáng |
| `App/Glass.swift` | `.glass()`, `.pane()`, `.shadowRoom()` |
| `App/VocabApp.swift` | `GoldButton`, `QuietButton`, `Chip`, `TabHeader`, `panel()`, `night()` |
| `Shared/WidgetViews.swift`, `App/LockBoard.swift` | Widget và khung trên Màn hình khóa |

Vai trò của màu hay dùng:

| Vai trò | Tên | Tối | Sáng |
|---|---|---|---|
| Chữ chính | `snow`, `cream` | `#FFFFFF`, `#F7F1E6` | `#14213A`, `#1B2A44` |
| Chữ phụ | `mist`, `haze` | `#CDD7E6`, `#C3CEDF` | `#35435C` |
| Nhấn bằng chữ | `gold` | `#F5BA6E` | `#7A4900` |
| Đúng, sai | `good`, `bad` | `#8FDCA4`, `#F79AA0` | `#1B6B3A`, `#A82F38` |
| Viền đang chọn | `rim` | `#F9CB6D` | `#B36F12` |
| Nút chính | chuyển `#F2B769` sang `#E19537`, chữ `ink` | như nhau | như nhau |

- **Chữ:** cụm tiếng Anh và tiêu đề lớn dùng chữ có chân `.title(cỡ)`. Còn lại dùng phông hệ thống. Khi vẽ ngoài app: Gelasio và Inter. Phông phải
  có đủ dấu tiếng Việt và ký hiệu IPA.
- **Hình khối:** nút chính cao 60, bo 20. Thẻ `panel()` bo 28. Nút phụ và chip bo tròn hết, cao từ 44.
- **Kính:** thẻ dùng kính, nút nằm trên kính dùng `pane`. Không chồng kính lên kính. Thẻ nhiều chữ dùng `dense`.
- **Nét riêng:** mỗi cụm đã thuộc là một đèn sáng. Dùng lại ý này cho tiến độ, đừng thêm ẩn dụ khác.
- Chữ dài không nằm thẳng trên phần tranh sáng, lót kính cho nó.
- Không có gói PRO, quảng cáo hay ổ khóa trả tiền.

Khi số trong `quy-tac-ve.md` khác với màn đang có, theo màn đang có. Màu mới chỉ thêm khi không màu nào ở trên hợp, và thêm vào `Theme.swift`.

**Chữ trên giao diện:** tiếng Việt đời thường, câu ngắn, viết hoa chữ đầu câu. Nút ghi đúng việc sẽ xảy ra. Báo lỗi nói sai ở đâu và sửa thế nào.
Số liệu mẫu phải nói rõ là mẫu.

## 5. Giới hạn của iOS

- Khung vẽ 390 × 844, chừa 54 ở trên và 34 ở dưới. Không vẽ thanh trạng thái giả.
- Widget Màn hình khóa: hệ thống tự tô một màu, khoảng 160 × 72 cho ô chữ nhật, một dòng cho ô trên đồng hồ. Ô chữ nhật có nút được nhưng chỉ chạy sau khi mở
  khóa; dòng trên đồng hồ thì không có nút. Đúng hay sai phải đọc được mà không cần màu.
- Khung Live Activity: cao tối đa 160, tự tắt sau 8 giờ, nút cần mở khóa máy. Trả lời khi máy còn khóa thì dùng nút của thông báo.
- Thứ gì iOS không làm được thì không vẽ như thể làm được.
- Vẽ bằng thành phần dựng được trong SwiftUI từ iOS 17. Kính thật chỉ có từ iOS 26, nên máy cũ vẫn phải đẹp với kính mờ.

## 6. Kiểm trước khi báo xong

Đo bằng công cụ trước, nhìn ảnh sau. Chỉ đánh dấu mục đã làm thật:

- [ ] Không có chữ bị cắt, tràn khung, che nhau hoặc nằm dưới nút. Phiên âm không gãy giữa chữ.
- [ ] Tương phản chữ thường từ 4.5:1, chữ từ 24 trở lên 3:1, ở cả nền sáng và tối, đo trên phần nền sáng nhất và tối nhất sau chữ.
- [ ] Vùng chạm từ 44, chữ không nhỏ hơn 12.
- [ ] Bóng của thẻ không bị cắt vuông, kính sáng không thành mảng trắng đục.
- [ ] Đã xem từng trạng thái, không chỉ màn đẹp nhất.
- [ ] Đặt cạnh các màn cũ và ảnh mẫu, trông cùng một app.
- [ ] Đã soát danh sách "bản vẽ đơ" trong `quy-tac-ve.md`.

Khi giao, nói bằng tiếng Việt: đã vẽ gì, chỗ nào là đoán, chỗ nào cần người dùng chốt.
