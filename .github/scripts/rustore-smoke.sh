#!/usr/bin/env bash
set -euo pipefail
app=com.texasprogram.app
mkdir -p phone
trap 'adb logcat -d -b crash > phone/crash.log || true' EXIT
# Only read the crash buffer. Clearing all buffers fails on some Oreo images.
adb wait-for-device
launch() {
  adb shell am start -W -n "$app/.MainActivity" | tee "phone/$1.txt"
  sleep 6
  adb shell pidof "$app" || adb shell ps -A | grep -F "$app"
  adb exec-out screencap -p > "phone/$1.png"
  adb shell uiautomator dump /sdcard/window.xml
  adb pull /sdcard/window.xml "phone/$1.xml"
  grep -q "package=\"$app\"" "phone/$1.xml"
}
adb install STRAIN.apk
launch previous
python3 .github/scripts/rustore-onboarding.py
adb install -r STRAIN-RuStore-*.apk
launch updated
grep -Eq 'text="(Workout|Тренировка)"' phone/updated.xml
if grep -Ei "Выбери программу|Choose a program" phone/updated.xml; then exit 1; fi
adb shell am force-stop "$app"
launch cold
adb shell input keyevent KEYCODE_HOME
launch resume
adb uninstall "$app"
adb install STRAIN-RuStore-*.apk
adb shell svc wifi disable
adb shell svc data disable
launch fresh
PHASE=offline- python3 .github/scripts/rustore-onboarding.py
adb logcat -d -b crash > phone/crash.log
if grep -Fq "Process: $app" phone/crash.log; then exit 1; fi
