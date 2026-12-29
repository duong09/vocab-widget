---
name: sumhy-noi-dung
description: >-
  Thêm hoặc sửa nội dung học của Sumhy trong core/data: cụm từ, câu ví dụ, phiên âm, bài đọc, đề IELTS, TOEIC, VSTEP và
  hội thoại luyện nói. Dùng khi người dùng muốn thêm từ, thêm chủ đề, sửa nghĩa, sửa phiên âm, soạn bài đọc, đề hoặc
  hội thoại, hoặc khi build hỏng ở bước kiểm bộ cụm từ.
---

# sumhy-noi-dung

Nội dung là thứ người học tin và chép theo. Một nghĩa sai hay một phiên âm sai bị học thuộc còn tệ hơn một lỗi giao diện.

## Luật chung

1. **Mã (`id`) là khóa của tiến độ học.** Không đổi, không dùng lại, không xóa mã đã phát hành. Sửa chữ thì giữ mã.
2. Tiếng Anh tự nhiên, đúng cấp. Nghĩa tiếng Việt là cách người Việt nói hằng ngày, không dịch từng chữ.
3. Đề và bài đọc tự soạn. Không chép từ đề thật, sách hay báo.
4. Số liệu, tên người, sự kiện trong bài đọc phải tra lại nguồn.
5. Không sửa tay `ipa.txt` và `ipa_cau.txt`. Hai tệp này do máy sinh, GitHub so từng dòng.

## Các tệp

| Tệp | Dạng | Ràng buộc |
|---|---|---|
| `phrases.txt` | `mã\|chủ đề\|loại\|cấp\|cụm\|nghĩa\|giải thích tiếng Anh\|câu ví dụ\|dịch câu` | Đủ 9 trường. Nghĩa ≤ 25 ký tự, giải thích ≤ 55, câu ≤ 95. Không trùng mã, không trùng nghĩa. Câu phải chứa cụm. Nhiều chủ đề ngăn bằng dấu phẩy |
| `cau.txt` | `mã\|câu\|dịch` | Câu ví dụ thứ hai trở đi. Cũng phải chứa cụm |
| `nen.txt` | Từ nền | Cụm phải có chủ đề `core` hoặc `acad` và ít nhất hai câu |
| `do.txt` | `dải\|từ\|nghĩa đúng\|ba nghĩa sai` của bài đo vốn từ | Nghĩa ≤ 30 ký tự. Nghĩa sai cùng loại từ, dài ngang nghĩa đúng và không đúng với bất kỳ nghĩa nào khác của từ |
| `readings.json` | Bài đọc theo ngày | 150 đến 300 từ, ít nhất 3 câu hỏi 4 lựa chọn có `why`, ít nhất 6 cụm được đánh dấu |
| `exams.json` | Đề thi | Mỗi câu một đáp án chắc chắn và lý do dẫn từ bài. Giữ cấu trúc phần và số câu đang có của từng đề |
| `talks.json` | Hội thoại luyện nói | Người kia nói trước rồi hai bên luân phiên. Mọi chữ của người học phải có trong từ điển phát âm |

Các giới hạn độ dài đến từ widget Màn hình khóa. Dài hơn thì chữ bị cắt, nên hãy viết lại câu, đừng nới giới hạn.

## Làm

```bash
npm install --no-save --no-package-lock --silent cmu-pronouncing-dictionary@3.0.0
node tools/content.mjs check                         # trường, độ dài, trùng lặp
node tools/content.mjs noi                           # chữ trong hội thoại
node tools/content.mjs ipa core/data/ipa.txt         # sinh lại sau khi đổi cụm
node tools/content.mjs cau core/data/ipa_cau.txt     # sinh lại sau khi đổi cụm hoặc câu
cargo test --manifest-path core/Cargo.toml           # bài đọc, đề, hội thoại, từ nền
git diff --stat core/data
```

- Đọc `git diff` của hai tệp phiên âm: chỉ các dòng vừa thêm hoặc sửa được đổi.
- Chữ có hai cách đọc theo nghĩa (`read`, `live`, `record`, `use`…): kiểm từng câu. Sai thì thêm vào `BY_PHRASE`, `IN_SENTENCE` hoặc `FIXED` trong
  `tools/content.mjs`.
- Chủ đề mới phải thêm ở `App/Onboarding.swift` và xét `core/src/path.rs`. Đó là đổi mã, dùng `sumhy-code`.

## Soát trước khi giao

Đọc lại từng mục như một người học:

- Nghĩa có khớp với cách dùng **trong câu ví dụ** không?
- Hai cụm khác nhau có nghĩa gần giống đến mức câu hỏi trắc nghiệm có hai đáp án đúng không?
- Với đề và bài đọc: tự làm lại mà không nhìn đáp án. Khác đáp án thì xem lại câu hỏi.

Báo số mục đã thêm theo chủ đề và cấp, và những mục còn phân vân để người dùng quyết. Đẩy mã theo `sumhy-build`.
