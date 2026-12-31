#!/bin/bash
# Chụp các màn hình trên máy giả lập để kiểm bằng mắt. Tham số: file .app và thư mục ảnh.
set -euo pipefail
APP=$1
OUT=$2
ID=vn.sumhy.app
mkdir -p "$OUT"
UDID=$(xcrun simctl list devices available -j | node -e '
  const d = JSON.parse(require("fs").readFileSync(0)).devices;
  const all = Object.entries(d).filter(([k]) => k.includes("iOS")).sort().reverse().flatMap(([, v]) => v);
  console.log((all.find((x) => /^iPhone \d+$/.test(x.name)) ?? all.find((x) => x.name.startsWith("iPhone"))).udid);')
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
shot() { # tên ảnh, màn hình, chuẩn bị
  xcrun simctl launch --terminate-running-process "$UDID" "$ID" -shot "$2" -prep "${3:-none}" -theme "${THEME:-dark}" >/dev/null
  sleep "${WAIT:-3}"
  xcrun simctl io "$UDID" screenshot "$OUT/$1.png" >/dev/null 2>&1
}
# Màn đăng nhập chụp trước khi có dữ liệu mẫu, vì có tiến độ thì màn hiện thêm một lời báo.
WAIT=8 shot 80-gate gate
for s in signin signin-error signin-offline signin-reset signup signup-exists; do shot "81-$s" "$s"; done
shot 00-setup-purpose setup-0
shot 00-setup-time setup-1
shot 00-setup-level setup-2
shot 01-level level
shot 02-topic topic
shot 03-today-pick today profile
shot 04-today today goal
shot 05-card card
shot 07-speak speak
shot 07-speak-tranh speak-v02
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
shot 54-add-form add-form
shot 54-add-run add-run
shot 54-add-refused add-refused
shot 55-write-good write-good
shot 55-write-bad write-bad
shot 55-write-nokey write-nokey
shot 56-key key
shot 56-paint-key paint-key
shot 04b-goal today-goal
shot 06-choose round-choose-v02
shot 06-choose-wrong round-choose-v02-wrong
shot 06-choose-right round-choose-v02-right
shot 06-fill round-fill-l12
shot 06-fill-right round-fill-l12-right
shot 06-recall round-recall-t009
shot 06-recall-near round-recall-t009-near
shot 06-recall-wrong round-recall-c17-wrong
shot 06-recall-plain round-recall-v41
shot 05-card-picture card-v02
shot 30-flash flash
for s in quiz-v02 seen-v02 front-v02 front-v41 back-v02 back-v41 end-v02; do shot "31-flash-$s" "flash-$s"; done
shot 07-sentence sentence-i098
shot 08-scored-sentence scoreds-i098
shot 08-scored scored
shot 09-result result pass
shot 10-library library
shot 10b-library-psy library-psy
shot 11-widget-full widget demo,full
shot 11b-held held full
shot 12-gallery-full gallery full
shot 12b-gallery-all gallery all
shot 12c-gallery-few gallery few
for w in wide wide-ask wide-plain wide-result; do shot "19-$w" "$w"; done
shot 17-customize customize
shot 18-customize-lock customize-lock
shot 13-widget-quiz widget quiz
shot 14-gallery-ask gallery quiz,next
shot 14d-hoi hoi
shot 14a-gallery-ask2 gallery next
shot 14b-gallery-right gallery right
shot 14c-gallery-wrong gallery next,wrong
for id in i099 i098 i049 t091 i019 h001 x056; do shot "40-fit-$id" "fit-$id"; done
for id in t110 i138 t093; do shot "43-fitr-$id" "fitr-$id"; done
for id in i082 i121 i015; do
  shot "41-card-$id" "card-$id"
  shot "42-scored-$id" "scored-$id"
done
shot 15-milestone milestone
shot 15-milestone-end milestone-end
shot 16-settings settings
shot 16-settings-account settings-account
shot 20-practice practice profile
shot 21-practice-later practice levels
shot 22-quiz-definition quiz-0-wrong
shot 23-quiz-meaning quiz-1-right
shot 24-quiz-fill quiz-2-wrong
shot 25-quiz-listen quiz-3
shot 26-quiz-match quiz-4
shot 27-quiz-pass quiz-pass
shot 28-quiz-fail quiz-fail
shot 60-vocab vocab
shot 61-vocab-ask vocab-ask
shot 62-vocab-result vocab-result vocab
shot 62-vocab-missed vocab-missed
shot 62-vocab-unsure vocab-unsure
shot 63-today-gaps today
shot 64-library-core library-core
shot 65-path-fresh path-fresh path
shot 65-path path path,demo,pass
shot 65-path-late path path-late
shot 66-today-path today path
shot 67-backup backup
for s in list empty loading denied nonet ask; do shot "67-backup-$s" "backup-$s"; done
shot 68-account account
for s in in late email delete merge foreign; do shot "68-account-$s" "account-$s"; done
shot 80-gate-progress gate profile
shot 82-today-expired today-expired profile,goal
shot 70-exams exams exam-draft,exam-done
shot 71-exam-setup exam-setup-toeic1
shot 71-exam-setup-full exam-setupfull-toeic1
shot 72-exam-part5 exam-run-toeic1-0
shot 72-exam-part6 exam-run-toeic1-30
shot 72-exam-part7 exam-run-toeic1-46
shot 73-exam-tfng exam-run-ielts1-0
shot 73-exam-headings exam-run-ielts1-1
shot 73-exam-words exam-words-ielts1-0
shot 73-exam-vstep exam-run-vstep1-0
shot 74-exam-map exam-map-toeic1-30
shot 75-exam-result exam-result-toeic1
shot 76-exam-review exam-review-toeic1-31
shot 76-exam-review-words exam-reviewwords-ielts1-0
shot 76-exam-review-tfng exam-review-ielts1-0
shot 77-talk talk
WAIT=6 shot 77-talk-run talk-run
for s in nokey offline preview model listen hidden fix melody tips fix-skip reply end; do shot "77-talk-$s" "talk-$s"; done
for s in first intro ready listen pass tips retry stage sentence unheard over record; do shot "78-dare-$s" "dare-$s"; done
# Giao diện sáng: mỗi kiểu màn một ảnh, dùng dữ liệu đã có từ các ảnh trên.
export THEME=light
light() { shot "90-sang-$1" "$2" "${3:-none}"; }
light today today full
light goal today-goal
light library library
light widget widget
light hoi hoi
light practice practice
light exams exams
light settings settings
light card card
light choose-wrong round-choose-v02-wrong
light recall-near round-recall-t009-near
light flash flash
light flash-quiz flash-quiz-v02
light flash-seen flash-seen-v02
light flash-front flash-front-v41
light flash-back flash-back-v02
light flash-end flash-end-v02
light scored scored
light result result
light milestone milestone
light milestone-end milestone-end
light quiz-wrong quiz-0-wrong
light quiz-match quiz-4
light quiz-pass quiz-pass
light reading reading
light reading-quiz reading-quiz
light path path
light vocab-ask vocab-ask
light vocab-missed vocab-missed
light customize customize
light gallery gallery
light signin signin
light setup setup-0
light topic topic
light exam-run exam-run-toeic1-0
light exam-map exam-map-toeic1-30
light exam-review exam-review-toeic1-31
light gallery-ask gallery quiz,next
light talk talk
for s in preview model fix melody tips reply end; do light "talk-$s" "talk-$s"; done
for s in intro listen pass tips retry stage unheard record; do light "dare-$s" "dare-$s"; done
