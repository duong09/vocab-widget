#!/bin/bash
# Cho giọng của máy Mac đọc cụm từ rồi chấm bằng app trên máy giả lập: đọc đúng, đọc cụm khác, giọng Việt đọc tiếng Anh.
set -euo pipefail
OUT=$1
DIR=$PWD/build/voices
ID=vn.sumhy.app
rm -rf "$DIR"
mkdir -p "$DIR"
say -v '?' | grep -E 'en_US|en_GB|vi_VN' || true
speak() { say -v "$1" -o "$2" --file-format=WAVE --data-format=LEI16@16000 "$3" || rm -f "$2"; }
# Lấy cách quãng khoảng 100 cụm cho nhanh.
grep -v '^#' core/data/phrases.txt | awk 'NR % 7 == 1' | cut -d'|' -f1,5 > "$DIR/list.txt"
LAST=$(tail -1 "$DIR/list.txt" | cut -d'|' -f2)
while IFS='|' read -r id text; do
  speak Samantha "$DIR/$id-dung.wav" "$text"
  speak Daniel "$DIR/$id-anh.wav" "$text"
  speak Samantha "$DIR/$id-khac.wav" "$LAST"
  speak Linh "$DIR/$id-viet.wav" "$text"
  LAST=$text
done < "$DIR/list.txt"
# Chấm cả câu ví dụ: đọc đúng câu, đọc câu khác, giọng Việt đọc.
grep -v '^#' core/data/phrases.txt | awk 'NR % 20 == 3' | cut -d'|' -f1,8 > "$DIR/cau.txt"
LAST=$(tail -1 "$DIR/cau.txt" | cut -d'|' -f2)
while IFS='|' read -r id text; do
  speak Samantha "$DIR/$id-caudung.wav" "$text"
  speak Daniel "$DIR/$id-cauanh.wav" "$text"
  speak Samantha "$DIR/$id-caukhac.wav" "$LAST"
  speak Linh "$DIR/$id-cauviet.wav" "$text"
  LAST=$text
done < "$DIR/cau.txt"
START=$(date '+%Y-%m-%d %H:%M:%S')
touch "$DIR/bat-dau"
# simctl in ra "<mã app>: <số tiến trình>".
PID=$(xcrun simctl launch --terminate-running-process booted "$ID" -grade "$DIR" | awk '{ print $NF }')
alive() { kill -0 "$PID" 2>/dev/null; }
# Đợi tối đa 20 phút, dừng sớm nếu app đã thoát.
for _ in $(seq 1 240); do
  grep -qs '^xong' "$DIR/cham.txt" && break
  alive || break
  sleep 5
done
# Chép phần đọc giọng trước, để khi thiếu cham.txt vẫn biết app chạy tới đâu.
for f in giong-doc.txt toc-do.txt luyen-noi.txt; do
  if [ -f "$DIR/$f" ]; then cp "$DIR/$f" "$OUT/$f"; cat "$OUT/$f"; echo; else echo "không có $f"; fi
done
if [ ! -f "$DIR/cham.txt" ]; then
  if alive; then STATE="còn chạy, hết giờ chờ"; else STATE="đã thoát"; fi
  echo "Không có cham.txt. App (tiến trình $PID) $STATE. Mở lúc $START, kiểm lúc $(date '+%Y-%m-%d %H:%M:%S')." | tee "$OUT/voices-app.txt"
  xcrun simctl spawn booted log show --style compact --start "$START" --predicate 'process == "VocabApp"' 2>&1 | tail -n 5000 > "$OUT/voices-app.log" || true
  # Máy cần ít giây để viết xong tệp .ips.
  alive || sleep 20
  find "$HOME/Library/Logs/DiagnosticReports" -name 'VocabApp*.ips' -newer "$DIR/bat-dau" -exec cp {} "$OUT/" \; 2>/dev/null || true
  exit 1
fi
cp "$DIR/cham.txt" "$OUT/cham.txt"
node -e '
  const rows = require("fs").readFileSync(process.argv[1], "utf8").split("\n").filter((l) => l.includes("|")).map((l) => l.split("|"));
  const by = {};
  for (const r of rows) (by[r[0].split("-")[1]] ??= []).push(r);
  for (const [k, l] of Object.entries(by)) {
    const raw = l.map((r) => +r[2]).sort((a, b) => a - b), q = (p) => raw[Math.floor(p * (raw.length - 1))].toFixed(2);
    console.log(k, "số bản", l.length, "đạt", l.filter((r) => +r[1] >= 80).length, "điểm thô 5/25/50/75%:", q(0.05), q(0.25), q(0.5), q(0.75), "ví dụ thời gian", l[3][3]);
  }' "$OUT/cham.txt"
