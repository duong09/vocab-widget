#!/bin/bash
# Chụp khung to trên Màn hình khóa của máy giả lập. Hỏng thì bỏ qua, không chặn việc build.
OUT=$1
ID=vn.vocabwidget.hello
open -a Simulator
sleep 8
key() { osascript -e 'tell application "Simulator" to activate' -e "tell application \"System Events\" to keystroke \"$1\" using {$2}"; }
snap() { xcrun simctl io booted screenshot "$OUT/$1.png" >/dev/null 2>&1; }
for step in full:30-lock-full quiz:31-lock-quiz; do
  xcrun simctl launch --terminate-running-process booted "$ID" -shot widget -prep "${step%%:*}" >/dev/null
  sleep 6
  key l "command down"
  sleep 3
  key h "command down, shift down"
  sleep 4
  snap "${step##*:}"
  key h "command down, shift down"
  sleep 3
done
xcrun simctl launch --terminate-running-process booted "$ID" -shot widget -prep full >/dev/null
sleep 5
snap 32-widget-tab
xcrun simctl launch booted com.apple.Preferences >/dev/null
sleep 5
snap 33-island
exit 0
