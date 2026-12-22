#!/usr/bin/env bash
set -euo pipefail

# Runs one integration test on the booted emulator. Called by the "Run test on
# emulator" step of .github/workflows/android-e2e.yaml after the APK build
# started in the background.
#
# Env: TEST (integration_test/<name>_test.dart), MODE (debug or release),
# QA_DEFINES (defines file to delete)
# Output: build/e2e/{screenshots,video,logs}

out=build/e2e
mkdir -p "$out/screenshots" "$out/video" "$out/logs"
mode=${MODE:-debug}
apk=build/app/outputs/flutter-apk/app-pichu-$mode.apk

echo "Waiting for the APK build…"
while [ ! -f "$out/build.exit" ]; do
  kill -0 "$(cat "$out/build.pid")" 2>/dev/null || break
  sleep 2
done
rm -f "$QA_DEFINES"
if [ "$(cat "$out/build.exit" 2>/dev/null)" != 0 ]; then
  tail -n 60 "$out/logs/build.log"
  echo "::error::APK build failed (see logs/build.log)"
  exit 1
fi
echo "::notice::APK built; starting the test"

# -g grants runtime permissions (notifications), so no system dialog covers the app.
adb install -r -g "$apk" >/dev/null
adb logcat -c

# screenrecord stops after 3 minutes, so record in parts until told to stop.
(
  i=0
  while [ ! -f "$out/stop-recording" ]; do
    i=$((i + 1))
    adb shell screenrecord --time-limit 180 --bit-rate 4000000 "/sdcard/e2e-$i.mp4" || break
  done
) &
recorder=$!

status=0
if [ "$mode" = release ]; then
  # A release app takes no driver: launch it, let the test run, then look.
  pkg=cloud.durian.pichu.alcohol.neon.app
  adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 >/dev/null
  sleep 25
  adb exec-out screencap -p >"$out/screenshots/release-running.png"
  # Close whatever dialog is up (RevenueCat's ends the app when closed).
  adb shell input keyevent KEYCODE_BACK
  sleep 5
  adb exec-out screencap -p >"$out/screenshots/release-after-back.png"
  if adb shell pidof "$pkg" >/dev/null; then
    echo "::notice::The release app is still running."
  else
    echo "::error::The release app ended."
    status=1
  fi
else
  SCREENSHOT_DIR="$out/screenshots" flutter drive \
    --driver test_driver/integration_test.dart \
    --target "$TEST" \
    --use-application-binary "$apk" \
    --no-pub \
    2>&1 | tee "$out/logs/drive.log" || status=$?
fi

touch "$out/stop-recording"
adb shell pkill -INT screenrecord || true
wait "$recorder" || true
sleep 1
for f in $(adb shell 'ls /sdcard/e2e-*.mp4' 2>/dev/null | tr -d '\r'); do
  adb pull "$f" "$out/video/" >/dev/null
done
adb logcat -d >"$out/logs/logcat.txt" || true

exit "$status"
