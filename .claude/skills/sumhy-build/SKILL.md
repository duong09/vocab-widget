---
name: sumhy-build
description: >-
  Đẩy mã, theo dõi GitHub Actions, xem ảnh chụp và giao bản cài của Sumhy. Dùng khi cần commit hoặc push lên app-thu-1,
  đặt số bản, chạy lại build, tìm vì sao build hỏng, xem ảnh màn hình trong ci-out, lấy liên kết IPA, hoặc phối hợp với
  luồng khác đang sửa cùng repo, kể cả khi người dùng chỉ hỏi "có bản mới chưa", "build xong chưa", "cho tôi link cài".
---

# sumhy-build

Không có máy Mac riêng. Mọi lần biên dịch chạy trên GitHub Actions (`.github/workflows/build.yml`), một lượt đủ mất 60 đến 95 phút.
Vì vậy cần kiểm hết những gì kiểm được trên Linux trước khi đẩy.

## 1. Trước khi đẩy

1. Xong bước 3 và 4 của `sumhy-code`.
2. Fetch lại. `app-thu-1` đã đi tiếp thì rebase phần của mình rồi chạy lại các bài kiểm.
3. Có luồng khác đang sửa repo thì báo cho họ: commit gốc, tệp đụng tới, số bản định dùng. Hai luồng không lấy cùng một số.
4. Tăng `MARKETING_VERSION` và `CURRENT_PROJECT_VERSION` trong `project.yml` nếu bản này giao cho người dùng. `CURRENT_PROJECT_VERSION` luôn tăng.
5. `git add` từng tệp. Tên commit tiếng Việt, nói người dùng được gì: `Bản 0.23: bóng khung kính không còn bị cắt vuông góc`.

Việc dài hoặc dễ đụng nhau thì làm ở nhánh riêng, build xanh rồi mới gộp vào `app-thu-1`.

| Nhánh | Khi đẩy |
|---|---|
| `app-thu*` | Build và **đăng bản cài mới** `ban-thu-<số lượt chạy>` |
| Nhánh khác | Build, không đăng bản cài |
| `ci-out`, `ci-eval`, `danh-gia` | Kết quả của máy hoặc nhánh đánh giá riêng. Không đẩy mã app vào |

Chỉ sửa tài liệu hoặc skill: thêm `[skip ci]` vào tên commit, để không tốn một lượt build và không đẻ ra bản cài thừa.

Không force-push `app-thu-1`. Không đẩy commit rỗng để chạy lại build.

## 2. Theo dõi

```bash
gh api "repos/duong09/vocab-widget/actions/runs?branch=app-thu-1&per_page=5" \
  --jq '.workflow_runs[] | [.id, .run_number, .head_sha[0:7], .status, .conclusion] | @tsv'
gh api repos/duong09/vocab-widget/actions/runs/<id>/jobs --jq '.jobs[0].steps[] | [.name, .status, .conclusion] | @tsv'
```

Không ngồi chờ bằng `sleep`. Đặt lời nhắc rồi quay lại: bước "Build bản iPhone" thường xong sau 5 đến 10 phút kể từ lúc có máy, đó là lúc
biết Swift có biên dịch được không.

| Dấu hiệu | Nghĩa | Làm |
|---|---|---|
| Xếp hàng quá 15 phút rồi hỏng, không bước nào chạy | GitHub hết máy Mac | `gh api -X POST repos/duong09/vocab-widget/actions/runs/<id>/rerun-failed-jobs` |
| Hỏng ở "Kiểm bộ cụm từ" | Dữ liệu sai hoặc quên sinh lại phiên âm | `sumhy-noi-dung` |
| Hỏng ở "Build bản iPhone" | Lỗi Swift | Đọc `device.log`, sửa **mọi** lỗi trong đó rồi mới đẩy |
| Hỏng ở "Chấm thử giọng" | Giọng kém hoặc máy chậm | Đọc `cham.txt`. Không hạ ngưỡng |

## 3. Đọc kết quả

Nhánh `ci-out` bị lượt chạy sau cùng ghi đè, kể cả lượt của nhánh khác. Luôn so mã commit trước:

```bash
git fetch -q origin +ci-out:refs/remotes/origin/ci-out
git show origin/ci-out:status.txt                        # "success <mã commit>": phải là commit của mình
git show origin/ci-out:device.log | grep -E "error:"
git ls-tree -r --name-only origin/ci-out | grep png
git show "origin/ci-out:shots/<tên>.png" > /tmp/<tên>.png  # rồi mở ra xem
```

Mở ảnh của mọi màn đã đổi, cả nền sáng (`90-sang-*`) lẫn nền tối, và một hai màn dùng chung thành phần vừa sửa. Ảnh khung trên
Màn hình khóa chụp ở bước cuối.

## 4. Giao bản cài

Liên kết: `https://github.com/duong09/vocab-widget/releases/tag/ban-thu-<số lượt chạy>`. Kiểm tra trang phát hành có thật và đúng commit rồi mới gửi.

IPA được đăng trước khi chụp ảnh xong. Muốn đưa sớm thì nói rõ "chưa xem ảnh".

Dặn người dùng: cài đè lên bản cũ, **không xóa app**, vì xóa là mất tiến độ chưa đồng bộ. Thay đổi cần dán luật Firestore thì dặn làm trước khi cài.
