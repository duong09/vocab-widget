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
WAIT=8 THEME=light shot kinh-sang kinh
WAIT=5 shot kinh-toi kinh
WAIT=5 THEME=light shot hom-nay-sang today goal
