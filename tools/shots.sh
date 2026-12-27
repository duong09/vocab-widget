#!/bin/bash
# Chụp các màn hình trên máy giả lập để kiểm bằng mắt. Tham số: file .app và thư mục ảnh.
set -euo pipefail
APP=$1
OUT=$2
ID=vn.vocabwidget.hello
mkdir -p "$OUT"
UDID=$(xcrun simctl list devices available -j | node -e '
  const d = JSON.parse(require("fs").readFileSync(0)).devices;
  const all = Object.entries(d).filter(([k]) => k.includes("iOS")).sort().reverse().flatMap(([, v]) => v);
  console.log((all.find((x) => /^iPhone \d+$/.test(x.name)) ?? all.find((x) => x.name.startsWith("iPhone"))).udid);')
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
shot() { # tên ảnh, màn hình, chuẩn bị
  xcrun simctl launch --terminate-running-process "$UDID" "$ID" -shot "$2" -prep "${3:-none}" >/dev/null
  sleep "${WAIT:-3}"
  xcrun simctl io "$UDID" screenshot "$OUT/$1.png" >/dev/null 2>&1
}
WAIT=8 shot 01-level level
shot 02-topic topic
shot 03-today-pick today profile
shot 04-today today goal
shot 05-card card
shot 07-speak speak
shot 50-today-own today goal,own,read
shot 51-own-card own
shot 52-library-own library-own
shot 53-reading reading
shot 53-reading-quiz reading-quiz
shot 53-reading-phrase reading-phrase
shot 53-reading-word reading-word-the
shot 54-add add
shot 54-add-nokey add-nokey
shot 54-add-draft add-draft
shot 55-write-good write-good
shot 55-write-bad write-bad
shot 55-write-nokey write-nokey
shot 56-key key
shot 04b-goal today-goal
shot 06-round1 round-0-v05
shot 06-round2 round-1-v05-wrong
shot 06-round3 round-2-v05-right
shot 06-type round-go-v05
shot 06-type-wrong round-go-v05-wrong
shot 07-sentence sentence-i098
shot 08-scored-sentence scoreds-i098
shot 08-scored scored
shot 09-result result pass
shot 10-library library
shot 10b-library-psy library-psy
shot 11-widget-full widget demo,full
shot 12-gallery-full gallery full
shot 12b-gallery-all gallery all
shot 12c-gallery-few gallery few
shot 17-customize customize
shot 18-customize-lock customize-lock
shot 13-widget-quiz widget quiz
shot 14-gallery-ask gallery quiz,next
shot 14a-gallery-ask2 gallery next
shot 14b-gallery-right gallery right
shot 14c-gallery-wrong gallery next,wrong
for id in i099 i098 i049 t091 i019 h001; do shot "40-fit-$id" "fit-$id"; done
for id in t110 i138 t093; do shot "43-fitr-$id" "fitr-$id"; done
for id in i082 i121 i015; do
  shot "41-card-$id" "card-$id"
  shot "42-scored-$id" "scored-$id"
done
shot 15-milestone milestone
shot 16-settings settings
shot 20-practice practice profile
shot 21-practice-later practice levels
shot 22-quiz-definition quiz-0-wrong
shot 23-quiz-meaning quiz-1-right
shot 24-quiz-fill quiz-2-wrong
shot 25-quiz-listen quiz-3
shot 26-quiz-match quiz-4
shot 27-quiz-pass quiz-pass
shot 28-quiz-fail quiz-fail
