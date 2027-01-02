#!/usr/bin/env bash
set -euo pipefail

# build: two x86_64 release apps, one with the native Wisp player, one with Skia.
# run:   starts them on the booted emulator, takes pictures, counts late frames.
# ios:   builds for the simulator, opens the same screens and saves the iOS report.
# Called by the Expo motion workflows, on a disposable checkout only:
# the edits below open the measurement screen without a sign-in and must never
# reach a published app.

[[ ${GITHUB_ACTIONS:-} == true ]] || {
  echo "❌ This edits the sources. It runs only on a GitHub runner" >&2
  exit 1
}

apps=build/motion
out=build/motion/out
pkg=cloud.durian.pichu.alcohol.neon.app
mkdir -p "$out"

change() { # FILE OLD NEW: a changed source must stop the run, not slip through
  grep -qF "$2" "$1" || {
    echo "❌ $1 no longer has: $2" >&2
    exit 1
  }
  OLD=$2 NEW=$3 perl -0pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/g' "$1"
}

prepare() {
  # Keep the signed-out start screen. Only the fixture and the Day sheet it
  # opens need to be reachable without a session.
  local routes=expo/app/_layout.tsx
  # The app's own sheets, with the app's own options: else the pictures show a sheet nobody gets.
  change "$routes" '{sheetPages.map(' "{sheetPages.filter(name => !paperSheets.includes(name)).map("
  change "$routes" '<Stack.Screen name="measure" />' ''
  # The router falls back to the first available screen. Keep gate ahead
  # of the fixture so a launcher start exercises the signed-out app.
  change "$routes" '<Stack.Screen name="dev-config" />' '<Stack.Screen name="measure" />
        {paperSheets.map(name => <Stack.Screen key={name} name={name} options={sheetOptions(name)} />)}
        <Stack.Screen name="dev-config" />'
  change expo/src/Measure.tsx 'void meter.ready();' 'void meter.ready();
    setTimeout(() => void start(), 1500);'
}

report() {
  cat "$1"
  grep -q 'Overall ·' "$1" || return 1
  for section in Wisp Scroll Pencil Sheet; do
    grep -q "$section ·" "$1" || return 1
  done
  if grep -q 'no frames' "$1"; then
    echo "::error::Missing samples in $1" >&2
    return 1
  fi
}

ios_exit() {
  echo "Last stderr from $pkg (pid $pid)"
  tail -n 80 "$out/stderr.txt" || true
  # CrashReporter can finish writing a little after launchctl loses the pid.
  local file reports="$HOME/Library/Logs/DiagnosticReports"
  for _ in {1..5}; do
    for file in "$reports"/*.ips; do
      [[ -f $file && $file -nt $out/launch.txt ]] || continue
      if grep -Eq '"pid"[[:space:]]*:[[:space:]]*'"$pid"'([,[:space:]]|$)' "$file"; then
        cp "$file" "$out/crash.ips" || true
        echo "Crash report: ${file##*/}"
        head -c 24000 "$file" || true
        echo
        return
      fi
    done
    sleep 1
  done
  echo "No matching .ips report for pid $pid"
}

simulator() {
  prepare
  # A link from outside asks "Open in app?" and nobody is there to answer, so
  # the app goes to both screens by itself. The gallery shows one clip of each
  # picture file on the way.
  change expo/app/_layout.tsx "import { Stack } from 'expo-router';" "import { router, Stack } from 'expo-router';"
  change expo/app/_layout.tsx '    void loadAppearance();' '    void loadAppearance();
    setTimeout(() => router.push("/wisp-gallery"), 15000);
    setTimeout(() => router.push("/measure"), 27000);'
  # Record the signed-out route and its first layout, without printing any
  # account data. A running process alone cannot tell us what it displayed.
  change expo/app/_layout.tsx '    void loadAppearance();' '    console.info("neon-start root", Date.now());
    void loadAppearance();'
  change expo/app/gate.tsx '  const { state, auth, cheering } = useLogin();' '  const { state, auth, cheering } = useLogin();
  console.info("neon-start gate", Date.now(), state.status);'
  change expo/src/ui/SignInView.tsx '    <ScrollView
      contentContainerStyle={{' '    <ScrollView
      onLayout={event => {
        const { width, height } = event.nativeEvent.layout;
        console.info("neon-start landing", Date.now(), width, height);
      }}
      contentContainerStyle={{'
  change expo/src/features/dev/wispGalleryView.tsx "import { useState } from 'react';" "import { useEffect, useState } from 'react';"
  change expo/src/features/dev/wispGalleryView.tsx "useState<WispClip>('wave');" "useState<WispClip>('wave');
  useEffect(() => {
    setTimeout(() => setClip('crawl'), 4000);
    setTimeout(() => setClip('swing'), 8000);
  }, []);"
  # A working Skia fallback alone would leave the Metal path untested.
  change expo/modules/puppet/ios/MetalPlayer.swift 'command.commit()' 'if !reportedDraw {
            reportedDraw = true
            command.addCompletedHandler { completed in
                guard completed.status == .completed else { return }
                let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                try? "Metal".write(to: documents.appendingPathComponent("player.txt"), atomically: true, encoding: .utf8)
            }
        }
        command.commit()'
  change expo/modules/puppet/ios/MetalPlayer.swift 'private var next = 0' 'private var reportedDraw = false
    private var next = 0'
  change expo/modules/measure/ios/Meter.swift 'origin = CACurrentMediaTime()' 'origin = CACurrentMediaTime()
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? "started".write(to: folder.appendingPathComponent("started.txt"), atomically: true, encoding: .utf8)'
  change expo/modules/measure/ios/Meter.swift 'return lines.joined(separator: "\n")' 'let result = lines.joined(separator: "\n")
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? result.write(to: documents.appendingPathComponent("motion.txt"), atomically: true, encoding: .utf8)
        return result'
  local app container pid begin i
  udid=$(xcrun simctl list devices available -j | jq -er '
    [.devices | to_entries[] | select(.key | contains("iOS")) | .value[]
      | select(.name | startswith("iPhone")) | .udid] | first')
  xcrun simctl boot "$udid"
  trap 'xcrun simctl shutdown "$udid" || true' EXIT
  xcrun simctl bootstatus "$udid" -b

  # Reuse the repository's Bun shim, prebuild, pods and Release build.
  change scripts/ci/expo.sh 'generic/platform=iOS' "platform=iOS Simulator,id=$udid"
  change scripts/ci/expo.sh 'CODE_SIGNING_ALLOWED=NO build' "-derivedDataPath \"$PWD/$apps/DerivedData\" \\
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES DEBUG_INFORMATION_FORMAT=dwarf \\
    COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO build"
  local log="$PWD/$out/xcodebuild.log" status=0
  EXPO_XCODE_LOG="$log" ./scripts/ci/expo.sh ios || status=$?
  if [[ -f $log ]] && (($(wc -c <"$log") > 4194304)); then
    gzip "$log" || echo "Could not compress $log" >&2
  fi
  if ((status != 0)); then exit "$status"; fi
  app=("$apps"/DerivedData/Build/Products/Release-iphonesimulator/*.app)
  [[ ${#app[@]} == 1 && -d ${app[0]} ]]
  for asset in expo/modules/puppet/ios/Assets/wisp-*; do
    local resource="${app[0]}/${asset##*/}"
    if [[ ! -f $resource || -L $resource ]] || ! cmp "$asset" "$resource"; then
      echo "::error::Missing or incorrect app resource $resource" >&2
      exit 1
    fi
  done
  xcrun simctl install "$udid" "${app[0]}"
  begin=$SECONDS
  xcrun simctl launch --stdout="$PWD/$out/stdout.txt" --stderr="$PWD/$out/stderr.txt" "$udid" "$pkg" | tee "$out/launch.txt" || {
    tail -n 80 "$out/stderr.txt" || true
    exit 1
  }
  pid=$(awk '/: [0-9]+$/ { print $NF }' "$out/launch.txt")
  [[ $pid =~ ^[0-9]+$ ]]
  container=$(xcrun simctl get_app_container "$udid" "$pkg" data)

  capture() {
    xcrun simctl io "$udid" screenshot "$out/$1.png" || {
      ios_exit
      exit 1
    }
    xcrun simctl spawn "$udid" launchctl list | awk -v pid="$pid" '$1 == pid { running = 1 } END { exit !running }' || {
      echo "::error::App exited during $1" >&2
      ios_exit
      exit 1
    }
  }

  # Seconds after begin. A picture takes a while itself, so each waits for its
  # own moment instead of sleeping between two.
  at() { while ((SECONDS - begin < $1)); do sleep 0.2; done; }
  at 12
  capture start
  grep -hF 'neon-start ' "$out/stdout.txt" "$out/stderr.txt" || true
  at 19
  capture gallery-sitting
  at 23
  capture gallery-crawling
  at 27
  capture gallery-hanging
  cp "$container/Documents/player.txt" "$out/player.txt"
  grep -qx Metal "$out/player.txt"

  for ((i = 0; i < 300; i++)); do
    if [[ -s $container/Documents/started.txt ]]; then break; fi
    sleep 0.2
  done
  [[ -s $container/Documents/started.txt ]] || {
    capture not-started
    echo "::error::The measurement did not start" >&2
    exit 1
  }
  begin=$SECONDS
  # The twelve clips take two seconds each; then scroll, pencil and sheet.
  for i in 01 03 05 07 09 11 13 15 17 19 21 23 26 29 32 35 38 41 44 47 50 53 56 59; do
    at "$((10#$i))"
    capture "measure-$i"
  done
  for ((i = 0; i < 40; i++)); do
    if [[ -s $container/Documents/motion.txt ]]; then break; fi
    sleep 1
  done
  capture result
  cp "$container/Documents/motion.txt" "$out/motion.txt"
  grep -q 'iOS CADisplayLink' "$out/motion.txt"
  report "$out/motion.txt"
}

if [[ $1 == ios ]]; then
  simulator
  exit 0
fi

if [[ $1 == build ]]; then
  prepare
  change scripts/ci/expo.sh arm64-v8a x86_64
  change expo/modules/measure/android/src/main/java/trial/measure/MeasureModule.kt \
    'instance().finish()' 'instance().finish().also { android.util.Log.i("ExpoMotion", it) }'
  # After the numbers, the visit sheet opens by itself and stays for its picture.
  # shellcheck disable=SC2016 # JavaScript, not for this shell
  change expo/src/Measure.tsx 'setReport(`Expo ' 'setTimeout(() => void nav.open("visit", { visits: {
            subscribe: () => () => {}, snapshot: () => 0, refresh: async () => {},
            loading: false, streak: greeting.streak, best: greeting.count, greeting,
          } }), 3000);
          setReport(`Expo '
  ./scripts/ci/expo.sh android
  cp expo/android/app/build/outputs/apk/release/app-release.apk "$apps/native.apk"
  change expo/src/ui/Wisp.tsx 'Platform.Version >= 29' 'Platform.Version >= 99'
  ./scripts/ci/expo.sh android
  cp expo/android/app/build/outputs/apk/release/app-release.apk "$apps/skia.apk"
  if cmp -s "$apps/native.apk" "$apps/skia.apk"; then
    echo "❌ Both apps are the same" >&2
    exit 1
  fi
  exit 0
fi

[[ $1 == run ]] || exit 2
status=0
fail() {
  echo "::error::$1"
  status=1
}
picture() { adb exec-out screencap -p >"$out/$1.png"; }
# am ends with 0 even when nothing starts, so its words decide.
link() {
  local said
  said=$(adb shell am start -W -a android.intent.action.VIEW -d "$pkg:///$1" "$pkg" 2>&1) || true
  if [[ $said == *Error:* || $said != *"Status: ok"* ]]; then
    echo "$said"
    fail "the link to $1 did not open"
  fi
}
# As a home screen does it: ask for the component, then start that. Without
# one, am finds only filters that also have the category DEFAULT.
launch() {
  local component said
  component=$(adb shell cmd package resolve-activity --brief \
    -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$pkg" |
    tr -d '\r' | grep -F "$pkg/" | tail -n 1) || true
  if [[ -z $component ]]; then
    fail "$player: no launcher activity"
    return
  fi
  said=$(adb shell am start -W -n "$component" 2>&1) || true
  echo "$said" | tee "$out/$player-launch.txt"
  if [[ $said == *Error:* || $said != *"Status: ok"* ]]; then fail "$player: launcher failed"; fi
}
android_exit() {
  echo "Recent exits for $pkg"
  adb shell dumpsys activity exit-info "$pkg" | sed -n '1,36p' || true
  echo "Last app log lines"
  # The JS error and its stack can precede the line naming the process.
  # Read the buffer twice so the process and crash reporter PIDs match too.
  local log="$out/$player-exit.txt"
  adb logcat -d -v threadtime -s AndroidRuntime:V DEBUG:V ActivityManager:V ReactNativeJS:V >"$log" || true
  awk -v pkg="$pkg" '
    NR == FNR {
      if (index($0, pkg)) {
        if ($6 != "ActivityManager:") pid[$3] = 1
        if (match($0, /Start proc [0-9]+/)) pid[substr($0, RSTART + 11, RLENGTH - 11)] = 1
      }
      next
    }
    index($0, pkg) || ($3 in pid && $6 != "ActivityManager:") { print }
  ' "$log" "$log" | tail -n 80 || true
  echo "Focused window"
  adb shell dumpsys window windows | grep -E 'mCurrentFocus|mFocusedApp|mFocusedWindow' || true
}
alive() {
  local pids
  if ! pids=$(adb shell pidof "$pkg") || [[ -z ${pids//[[:space:]]/} ]]; then
    fail "$1: the app ended"
    android_exit
  elif adb logcat -d -b crash | grep -F "$pkg" >/dev/null; then
    fail "$1: a crash in the log"
    android_exit
  fi
}

for player in native skia; do
  adb uninstall "$pkg" >/dev/null 2>&1 || true
  adb install -g "$apps/$player.apk" >/dev/null
  adb logcat -c
  launch
  sleep 20
  picture "$player-start"
  alive "$player start"

  link wisp-gallery
  for i in 01 02 03 04 05 06 07 08 09 10; do
    sleep 1
    picture "$player-gallery-$i"
    adb shell input swipe 540 1800 540 900 300
  done
  alive "$player gallery"

  for round in 1 2 3; do
    adb shell am force-stop "$pkg"
    adb logcat -c -b main
    link measure
    sleep 5
    # Pictures cost frames: only in the first round, which the numbers leave out.
    if [[ $round == 1 ]]; then
      for i in $(seq -w 1 30); do
        picture "$player-measure-$i"
        sleep 1.5
      done
      sleep 25
      picture "$player-visit-sheet"
    else
      sleep 68
    fi
    adb logcat -d -v raw -s ExpoMotion:I >"$out/$player-round-$round.txt"
    if ! report "$out/$player-round-$round.txt"; then fail "$player round $round: incomplete report"; fi
    alive "$player round $round"
  done
  adb logcat -d >"$out/$player-log.txt" || true
done
exit "$status"
