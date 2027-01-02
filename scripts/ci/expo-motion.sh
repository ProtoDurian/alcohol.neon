#!/usr/bin/env bash
set -euo pipefail

# build: two x86_64 release apps, one with the native Wisp player, one with Skia.
# run:   starts them on the booted emulator, takes pictures, counts late frames.
# ios:   builds for the simulator, opens the same screens and saves the iOS report.
#        Then the list scrolls with three kinds of rows, all in the same app.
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
  # Signed out, the router opens the free page with the shortest name. A free
  # "day" would come before "gate", and is empty by itself: so the sheets of
  # the fixture are free only once the fixture is there.
  change "$routes" '<Stack.Screen name="dev-config" />' '<Stack.Screen name="measure" />
        <Stack.Protected guard={fixture}>
          {paperSheets.map(name => <Stack.Screen key={name} name={name} options={sheetOptions(name)} />)}
        </Stack.Protected>
        <Stack.Screen name="dev-config" />'
  change "$routes" "import { useEffect } from 'react';" "import { useEffect, useState } from 'react';"
  change "$routes" '  useScreenLifetime();' '  const [fixture, setFixture] = useState(false);
  useEffect(() => {
    Reflect.set(globalThis, "openFixture", () => setFixture(true));
  }, []);
  useScreenLifetime();'
  change expo/src/Measure.tsx 'void meter.ready();' 'void meter.ready();
    Reflect.get(globalThis, "openFixture")();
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

# Called by the simulator's EXIT trap.
# shellcheck disable=SC2329
ios_exit() {
  set +e
  echo "Failure on $run, pid ${pid:-unknown}"
  if [[ -n $documents && -s $documents/start.txt ]]; then
    cp "$documents/start.txt" "$out/$run-start.txt"
  fi
  local file
  for file in "$out/$run-start.txt" "$out/$run-stdout.txt" "$out/$run-stderr.txt"; do
    echo "=== ${file##*/} ==="
    if [[ -f $file ]]; then cat "$file"; else echo "No file"; fi
  done
  local predicate="eventMessage CONTAINS '$pkg'"
  if [[ $pid =~ ^[0-9]+$ ]]; then
    predicate="processIdentifier == $pid OR $predicate"
  fi
  echo "=== Simulator system log ==="
  xcrun simctl spawn "$udid" log show --last 5m --style compact --info --predicate "$predicate" >"$out/$run-system.log" 2>&1
  cat "$out/$run-system.log"
  [[ $pid =~ ^[0-9]+$ ]] || return 0
  # CrashReporter can finish writing a little after launchctl loses the pid.
  local reports="$HOME/Library/Logs/DiagnosticReports"
  for _ in {1..5}; do
    for file in "$reports"/*.ips; do
      [[ -f $file && $file -nt $out/$run-launch.txt ]] || continue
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

trace_start() {
  # Keep the trace independent of console stripping and the simulator's
  # stdout redirection. Only fixed labels and clocks enter these files.
  cat >expo/start-trace.js <<'TRACE'
const start = Date.now();
const ios = require('react-native').Platform.OS === 'ios';
const { File, Paths } = require('expo-file-system');
const document = name => new File(Paths.document, name + '.txt');
const trace = ios ? document('start') : null;
if (trace) trace.create({ overwrite: true });
function mark(name) {
  const now = Date.now();
  const line = 'neon-start ' + name + ' ' + now + ' +' + (now - start) + 'ms';
  if (trace) trace.writeSync(line + '\n', { append: true });
  else require('expo').requireNativeModule('Measure').trace(line);
}
function signal(name) {
  mark(name);
  if (ios) document(name).writeSync(String(Date.now()));
}
const pages = new Set();
function page(name) {
  if (pages.has(name)) return;
  pages.add(name);
  signal('page-' + name);
  if (name !== 'gate') clearInterval(beats);
}
mark('entry');
// For twenty seconds: does JavaScript run, and does the main thread answer it?
let beat = 0;
const beats = setInterval(() => {
  const n = ++beat;
  const asked = Date.now();
  if (n >= 20) clearInterval(beats);
  mark('js-alive-' + n);
  require('expo').requireNativeModule('Measure').beat()
    .then(() => mark('main-alive-' + n + '-after-' + (Date.now() - asked)), () => mark('main-failed-' + n));
}, 1000);
module.exports = { mark, signal, page };
TRACE
  change expo/index.ts "import './src/startup';" "require('./start-trace');
require('./src/startup');
require('./start-trace').mark('splash');"
  change expo/index.ts "import './src/services/pushTask';" "require('./src/services/pushTask');
require('./start-trace').mark('push');"
  change expo/index.ts "import 'expo-router/entry';" "require('expo-router/entry');
require('./start-trace').mark('router');"
  change expo/app/_layout.tsx '    void loadAppearance();' '    require("../start-trace").mark("root");
    void loadAppearance();'
  change expo/app/_layout.tsx '        screenLayout={({ route, children }) => (' '        screenLayout={({ route, children }) => (require("../start-trace").page(route.name), '
  change expo/src/startup.ts '  requestAnimationFrame(show);' '  requestAnimationFrame(() => {
    show();
    require("../start-trace").signal("first-screen");
  });'
  change expo/src/startup.ts '  SplashScreen.hide();' '  SplashScreen.hide();
  require("../start-trace").mark("splash-hidden");'
  change expo/app/gate.tsx '  const { state, auth, cheering } = useLogin();' '  const { state, auth, cheering } = useLogin();
  require("../start-trace").mark("gate-" + state.status);'
  change expo/src/auth/session.ts '      const raw = await this.store.read();' '      require("../../start-trace").mark("store-start");
      const raw = await this.store.read().catch((error: { code?: string; message?: string }) => {
        require("../../start-trace").mark("store-failed " + error.code + " " + error.message);
        throw error;
      });
      require("../../start-trace").mark("store-end");'
  change expo/src/ui/SignInView.tsx '    <ScrollView
      contentContainerStyle={{' '    <ScrollView
      onLayout={event => {
        const { width, height } = event.nativeEvent.layout;
        if (width && height) requestAnimationFrame(() => require("../../start-trace").signal("landing"));
      }}
      contentContainerStyle={{'
}

# A page that is not the app's own start would make every number after it wrong.
first_page() {
  local page
  page=$(awk '$2 ~ /^page-/ {print $2; exit}' "$1")
  [[ $page == page-gate ]] || {
    echo "::error::The app opened ${page:-no page}, not page-gate"
    return 1
  }
}

# The kinds of rows that one app shows one after the other:
#   canvas  as in 16bfc9d: the picture is a canvas, the ring has no view of its own
#   image   as now: the picture is an image, React Native cuts its corners round
#   bare    the same image, not cut
# There and back, so a machine that gets slower does not favour one of them.
row_kinds=(canvas image bare bare image canvas)
row_sources() {
  local svg name
  mkdir -p expo/assets/rows
  {
    cat <<'ROWS'
import { Canvas, Group, ImageSVG, rect, rrect, useSVG } from '@shopify/react-native-skia';
import { Asset } from 'expo-asset';
import { File, Paths } from 'expo-file-system';

const canvases: Record<string, number> = {
ROWS
    for svg in assets/habit_art/*.svg; do
      name=$(basename "$svg" .svg)
      cp "$svg" "expo/assets/rows/$name.svg"
      echo "  $name: require('./assets/rows/$name.svg'),"
    done
    cat <<'ROWS'
};
let kind = 'image';
export const rows = () => kind;
export const canvasOf = (name?: string): number | undefined => (name ? canvases[name] : undefined);
export function CanvasArt({ asset, size, radius }: { asset: number; size: number; radius: number }) {
  const svg = useSVG(Asset.fromModule(asset).uri || asset);
  return (
    <Canvas style={{ width: size, height: size }} importantForAccessibility="no-hide-descendants">
      <Group clip={rrect(rect(0, 0, size, size), radius, radius)}>
        <ImageSVG svg={svg} x={0} y={0} width={size} height={size} />
      </Group>
    </Canvas>
  );
}

type List = {
  getFirstItemOffset(): number;
  getChildContainerDimensions(): { height: number };
  getWindowSize(): { height: number };
  scrollToOffset(to: { offset: number; animated: boolean }): void;
};
type Meter = { start(pause: boolean): Promise<void>; finish(): Promise<string> };
const document = (name: string) => new File(Paths.document, name + '.txt');
const sleep = (ms: number) => new Promise(done => setTimeout(done, ms));
async function told(name: string) {
  while (!document(name).exists) await sleep(200);
  return document(name).textSync().trim();
}
/** The same four times two seconds as in the long run. */
function scroll(list: { current: List | null }) {
  const start = performance.now();
  return new Promise<void>(done => {
    const draw = () => {
      const t = (performance.now() - start) / 2000;
      const view = list.current;
      if (view) {
        const content = view.getFirstItemOffset() + view.getChildContainerDimensions().height;
        const extent = Math.max(0, content - view.getWindowSize().height);
        const part = t < 4 ? t % 1 : 1;
        const down = Math.floor(Math.min(t, 3.99)) % 2 === 0;
        view.scrollToOffset({ offset: extent * (down ? part : 1 - part), animated: false });
      }
      if (t < 4) requestAnimationFrame(draw);
      else done();
    };
    draw();
  });
}
/** The runner names the kind, looks at the machine and says go: nothing else runs beside a round. */
export async function run(list: { current: List | null }, show: (step: number) => void, meter: Meter) {
  for (let round = 1; ; round++) {
    kind = await told('rows-' + round + '-kind');
    // No step of the long run: the page shows the whole list, and a new one each time.
    show(100 + round);
    await sleep(3000);
    document('rows-' + round + '-ready').writeSync('ready');
    await told('rows-' + round + '-go');
    await meter.start(false);
    await scroll(list);
    const lines = (await meter.finish()).split('\n');
    const first = lines.findIndex(line => line.startsWith('Wisp ·'));
    const processor = lines.filter(line => line.startsWith('Processor'));
    document('rows-' + round).writeSync(
      [...lines.slice(first, first + 3), ...processor].join('\n').replace('Wisp', 'Rows') + '\n',
    );
  }
}
ROWS
  } >expo/row-rounds.tsx
  change expo/src/ui/art.tsx "import type { HabitArtProps } from './types';" "import { CanvasArt, canvasOf, rows } from '../../row-rounds';
import type { HabitArtProps } from './types';"
  change expo/src/ui/art.tsx 'export function HabitArt({ asset, size = 52, radius = 12 }: HabitArtProps) {' 'export function HabitArt({ asset, size = 52, radius = 12 }: HabitArtProps) {
  const canvas = rows() === "canvas" && canvasOf(Object.keys(habits).find(name => habits[name] === asset));
  if (canvas) return <CanvasArt asset={canvas} size={size} radius={radius} />;'
  change expo/src/ui/art.tsx 'style={{ width: size, height: size, borderRadius: radius }}' 'style={[{ width: size, height: size }, rows() === "bare" ? { overflow: "visible" } : { borderRadius: radius }]}'
  change expo/src/features/dashboard/HabitRow.tsx 'collapsable={false}' 'collapsable={require("../../../row-rounds").rows() === "canvas" ? undefined : false}'
  change expo/app/measure.tsx '<Today measurement={run} />' '<Today key={run.step < 100 ? 0 : run.step} measurement={run} />'
  change expo/src/Measure.tsx 'setReport(`Expo ' 'void require("../row-rounds").run(list, setStep, meter);
          setReport(`Expo '
  # How long the app itself was at work: counts also while no frame is late.
  change expo/modules/measure/ios/Meter.swift 'private var ready = false' 'private var ready = false
    private var mainStart: UInt64 = 0
    private var appStart: UInt64 = 0'
  change expo/modules/measure/ios/Meter.swift 'origin = CACurrentMediaTime()' 'mainStart = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        appStart = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
        origin = CACurrentMediaTime()'
  change expo/modules/measure/ios/Meter.swift 'if planted { lines' 'let mainWork = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - mainStart) / 1e6
        let appWork = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - appStart) / 1e6
        lines.append(String(format: "Processor: main thread %.0f ms, app %.0f ms", mainWork, appWork))
        if planted { lines'
}

# A fixed small sum, three times, in ms. The same on every machine and for every app.
machine() {
  perl -MTime::HiRes=time -e '
    for (1 .. 3) {
      my ($start, $x) = (time, 0);
      $x = ($x * 31 + $_) % 1000003 for 1 .. 5e6;
      push @ms, int((time - $start) * 1000);
    }
    print join(" ", sort { $a <=> $b } @ms), "\n"'
}

# Processor time of every process so far: pid, seconds, name.
processes() {
  ps -Ao pid=,time=,comm= | awk '{
    n = split($2, part, ":"); seconds = 0
    for (i = 1; i <= n; i++) seconds = seconds * 60 + part[i]
    name = $0; sub(/^ *[0-9]+ +[^ ]+ +/, "", name); sub(/.*\//, "", name)
    print $1, seconds, name
  }'
}

row_rounds() {
  local i round kind
  for i in "${!row_kinds[@]}"; do
    round=$((i + 1)) kind=${row_kinds[i]}
    echo "$kind" >"$documents/rows.tmp"
    mv "$documents/rows.tmp" "$documents/rows-$round-kind.txt"
    wait_for "rows-$round-ready"
    # One picture of each kind, before its round and never in it.
    if ((round <= 3)); then capture "rows-$kind"; fi
    echo "kind $kind" >"$out/rows-$round.txt"
    echo "load $(machine)" >>"$out/rows-$round.txt"
    processes >"$out/processes-before.txt"
    echo go >"$documents/rows.tmp"
    mv "$documents/rows.tmp" "$documents/rows-$round-go.txt"
    wait_for "rows-$round"
    processes >"$out/processes-after.txt"
    cat "$documents/rows-$round.txt" >>"$out/rows-$round.txt"
    echo "=== Round $round ==="
    cat "$out/rows-$round.txt"
    echo "Most processor time in this round, in seconds:"
    awk 'NR == FNR { before[$1] = $2; next }
      { used = $2 - before[$1]; $1 = ""; $2 = ""; if (used >= 0.1) printf "%.1f%s\n", used, $0 }
    ' "$out/processes-before.txt" "$out/processes-after.txt" | sort -rn | awk 'NR <= 6'
  done
  compare_rows "$out"/rows-[1-6].txt
}

# A kind is worse only when both its rounds are worse than both of the other.
compare_rows() {
  echo "=== Rows, late frames in % ==="
  awk '
    $1 == "kind" { kind = $2; n[kind]++ }
    $1 == "load" { load[++loads] = $3; printf "round %d, %s, load %d ms", loads, kind, $3 }
    /^Median / { median = $2 }
    /^Late / { value = $2 + 0; late[kind, n[kind]] = value; printf ", median %.1f ms, late %.1f", median, value }
    /^Processor/ { main[kind] += $4; app[kind] += $7; printf ", main thread %d ms, app %d ms\n", $4, $7 }
    function low(kind) { return late[kind, 1] < late[kind, 2] ? late[kind, 1] : late[kind, 2] }
    function high(kind) { return late[kind, 1] > late[kind, 2] ? late[kind, 1] : late[kind, 2] }
    function worse(a, b) { return low(a) > high(b) + 5 }
    function work(kind) {
      printf "%s: main thread %d ms, app %d ms a round\n", kind, main[kind] / 2, app[kind] / 2
    }
    END {
      if (loads != 6 || n["canvas"] != 2 || n["image"] != 2 || n["bare"] != 2) { print "Rounds are missing"; exit 1 }
      work("canvas"); work("image"); work("bare")
      least = most = load[1]
      for (i = 2; i <= 6; i++) { if (load[i] < least) least = load[i]; if (load[i] > most) most = load[i] }
      if (most > least * 1.3) printf "The machine changed while it ran: load %d to %d ms\n", least, most
      if (worse("image", "canvas")) {
        print "Verdict: our change. Images scroll worse than canvases on the same machine."
        if (worse("image", "bare")) print "The round cut of the image costs it: bare images scroll better."
        else print "Not the round cut: bare images are no better."
      } else if (worse("canvas", "image")) print "Verdict: not our change. Images scroll better than canvases."
      else if (high("image") <= 5 && high("canvas") <= 5) print "Verdict: fine. Both scroll well."
      else if (low("canvas") > 5) print "Verdict: the machine. Canvases are late too, and images are not clearly worse."
      else print "Verdict: open. The rounds of one kind differ too much."
    }' "$@"
}

simulator() {
  prepare
  trace_start
  row_sources
  # The runner acknowledges each picture before the app changes screens.
  # A slow simulated device can take any number of frames to open a route.
  change expo/app/_layout.tsx "import { Stack } from 'expo-router';" "import { router, Stack } from 'expo-router';"
  change expo/app/_layout.tsx '    void loadAppearance();' '    void loadAppearance();
    const { File, Paths } = require("expo-file-system");
    const open = new File(Paths.document, "open-gallery");
    const timer = setInterval(() => {
      if (!open.exists) return;
      clearInterval(timer);
      router.push("/wisp-gallery");
    }, 200);
    return () => clearInterval(timer);'
  change expo/src/features/dev/wispGalleryView.tsx "import { useState } from 'react';" "import { useEffect, useState } from 'react';
import { type NativeStackNavigationProp, router, useNavigation } from 'expo-router';"
  change expo/src/features/dev/wispGalleryView.tsx "useState<WispClip>('wave');" "useState<WispClip>('wave');
  const [laidOut, setLaidOut] = useState(false);
  const [presented, setPresented] = useState(false);
  const navigation = useNavigation<NativeStackNavigationProp<Record<string, undefined>>>();
  useEffect(() => {
    return navigation.addListener('transitionEnd', event => {
      if (!event.data.closing) setPresented(true);
    });
  }, [navigation]);
  useEffect(() => {
    if (!laidOut || !presented) return;
    const { File, Paths } = require('expo-file-system');
    const captured = new File(Paths.document, 'captured-' + clip);
    const frame = requestAnimationFrame(() => require('../../../start-trace').signal('gallery-' + clip));
    const timer = setInterval(() => {
      if (!captured.exists) return;
      clearInterval(timer);
      if (clip === 'wave') setClip('crawl');
      else if (clip === 'crawl') setClip('swing');
      else router.push('/measure');
    }, 200);
    return () => {
      cancelAnimationFrame(frame);
      clearInterval(timer);
    };
  }, [laidOut, presented, clip]);"
  change expo/src/features/dev/wispGalleryView.tsx '<View style={{ height: 300,' '<View onLayout={event => {
        if (event.nativeEvent.layout.width && event.nativeEvent.layout.height) setLaidOut(true);
      }} style={{ height: 300,'
  # A working Skia fallback alone would leave the Metal path untested.
  change expo/modules/puppet/ios/PuppetModule.swift 'metalPlayer.draw(on: metalLayer)' 'metalPlayer.draw(on: metalLayer, pose: rigPose)'
  change expo/modules/puppet/ios/MetalPlayer.swift 'func draw(on layer: CAMetalLayer)' 'func draw(on layer: CAMetalLayer, pose: String)'
  change expo/modules/puppet/ios/MetalPlayer.swift 'command.commit()' 'if !reportedDraw {
            reportedDraw = true
            command.addCompletedHandler { completed in
                guard completed.status == .completed else { return }
                let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                for name in ["player", "player-" + pose] {
                    try? "Metal".write(to: documents.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
                }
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
  change expo/modules/measure/ios/MeasureModule.swift 'Name("Measure")' 'Name("Measure")
        AsyncFunction("beat") { true }.runOnQueue(.main)'
  local app container begin i
  udid=$(xcrun simctl list devices available -j | jq -er '
    [.devices | to_entries[] | select(.key | contains("iOS")) | .value[]
      | select(.name | startswith("iPhone")) | .udid] | first')
  xcrun simctl boot "$udid"
  trap 'xcrun simctl shutdown "$udid" || true' EXIT
  xcrun simctl bootstatus "$udid" -b
  echo "Machine: $(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) processors, load $(machine) ms"
  local build_start=$SECONDS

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
  # Mostly React Native's own code, so the machine and not our change.
  awk -v s="$((SECONDS - build_start))" 'BEGIN {
    printf "Built in %d s: %.1f times trial 6 (602 s). Trial 8 took 1750 and 1893 s\n", s, s / 602 }'
  xcrun simctl install "$udid" "${app[0]}"
  echo "Machine before the app: load $(machine) ms"
  local now launch_ms
  # EXIT may run after the function's local variables have gone out of scope.
  run=cold
  documents=''
  pid=
  trap 'status=$?; if ((status)); then ios_exit; fi; xcrun simctl shutdown "$udid" || true; exit "$status"' EXIT
  container=$(xcrun simctl get_app_container "$udid" "$pkg" data)
  documents="$container/Documents"

  alive_ios() {
    xcrun simctl spawn "$udid" launchctl list | awk -v pid="$pid" '$1 == pid { running = 1 } END { exit !running }' || {
      echo "::error::App exited during $1" >&2
      exit 1
    }
  }

  capture() {
    xcrun simctl io "$udid" screenshot "$out/$1.png"
    alive_ios "$1"
  }

  # What the page shows and what each thread does, while it is still late.
  late() {
    echo "::warning::$1 is late on $run"
    capture "late-$run-$1" || true
    sample "$pid" 3 -file "$out/$run-$1-sample.txt" >/dev/null 2>&1 || echo "No sample of $pid"
    if [[ -f $out/$run-$1-sample.txt ]]; then head -n 160 "$out/$run-$1-sample.txt"; fi
  }

  wait_for() {
    local deadline=$((SECONDS + 120)) next_check=$SECONDS late_at=$((SECONDS + 15))
    while [[ ! -s $documents/$1.txt ]]; do
      if ((SECONDS >= deadline)); then
        echo "::error::Timed out waiting for $1 on $run" >&2
        capture "timeout-$1" || true
        exit 1
      fi
      if ((SECONDS >= next_check)); then
        alive_ios "$1"
        next_check=$((SECONDS + 2))
      fi
      if [[ $1 == first-screen || $1 == landing ]] && ((SECONDS >= late_at)); then
        late "$1"
        late_at=$deadline
      fi
      sleep 0.2
    done
  }

  for run in cold warm; do
    if [[ $run == warm ]]; then
      xcrun simctl terminate "$udid" "$pkg"
      rm -f "$documents/first-screen.txt" "$documents/landing.txt" "$documents/start.txt" "$documents/page-gate.txt"
    fi
    pid=
    launch_ms=$(perl -MTime::HiRes=time -e 'print int(time * 1000)')
    xcrun simctl launch --stdout="$PWD/$out/$run-stdout.txt" --stderr="$PWD/$out/$run-stderr.txt" "$udid" "$pkg" | tee "$out/$run-launch.txt"
    pid=$(awk '/: [0-9]+$/ { print $NF }' "$out/$run-launch.txt")
    [[ $pid =~ ^[0-9]+$ ]]
    wait_for first-screen
    first_page "$documents/start.txt" || exit 1
    wait_for landing
    now=$(cat "$documents/landing.txt")
    [[ $now =~ ^[0-9]+$ ]]
    echo "$run launch to signed-out layout: $((now - launch_ms)) ms"
    awk -v start="$launch_ms" '$2 == "first-screen" {print "First screen layout: " ($3 - start) " ms"; exit}' "$documents/start.txt"
    cp "$documents/start.txt" "$out/$run-start.txt"
    cat "$out/$run-start.txt"
    capture "$run-start"
  done

  touch "$documents/open-gallery"
  wait_for gallery-wave
  wait_for player
  wait_for player-sitting
  cp "$documents/player.txt" "$out/player.txt"
  grep -qx Metal "$out/player.txt"
  capture gallery-sitting
  touch "$documents/captured-wave"
  wait_for gallery-crawl
  wait_for player-crawling
  capture gallery-crawling
  touch "$documents/captured-crawl"
  wait_for gallery-swing
  wait_for player-hanging
  capture gallery-hanging
  touch "$documents/captured-swing"

  wait_for started
  cp "$documents/start.txt" "$out/$run-start.txt"
  # Only the measurement itself uses fixed time offsets, relative to its
  # native start signal rather than the much earlier process launch.
  at() { while ((SECONDS - begin < $1)); do sleep 0.2; done; }
  begin=$SECONDS
  # The twelve clips take two seconds each; then scroll, pencil and sheet.
  for i in 01 03 05 07 09 11 13 15 17 19 21 23 26 29 32 35 38 41 44 47 50 53 56 59; do
    at "$((10#$i))"
    # On a slow machine pictures queue up and run without a pause beside the numbers.
    if ((SECONDS - begin > 10#$i + 1)); then
      echo "No picture measure-$i: $((SECONDS - begin - 10#$i)) s late"
      continue
    fi
    capture "measure-$i"
  done
  wait_for motion
  capture result
  cp "$container/Documents/motion.txt" "$out/motion.txt"
  grep -q 'iOS CADisplayLink' "$out/motion.txt"
  report "$out/motion.txt"
  row_rounds
}

if [[ $1 == ios ]]; then
  simulator
  exit 0
fi

if [[ $1 == build ]]; then
  prepare
  trace_start
  change expo/modules/measure/android/src/main/java/trial/measure/MeasureModule.kt \
    'Name("Measure")' 'Name("Measure")
        AsyncFunction("beat") { true }.runOnQueue(Queues.MAIN)
        Function("trace") { text: String -> android.util.Log.i("ExpoStart", text) }'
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
# Every picture also asks which windows there are: "isn't responding" on one is red.
picture() {
  adb exec-out screencap -p >"$out/$1.png"
  local windows
  windows=$(adb shell dumpsys window windows 2>/dev/null | tr -d '\r') || true
  if [[ $windows == *"Application Not Responding: $pkg"* ]]; then
    not_responding "$1" window
  elif [[ $windows == *"Application Not Responding"* ]]; then
    echo "::warning::$1: another app is not responding"
  elif [[ $windows != *"Window #"* ]]; then
    echo "::warning::$1: no list of windows"
  fi
}
anr_open=
anr_told=
# LABEL window|log: tells each time the app did not answer once, with its reason
# and its main thread. The window stays where it is: the pictures show it.
not_responding() {
  local line trace
  line=$(adb logcat -d -b system -v threadtime | tr -d '\r' | grep -F "ANR in $pkg" | tail -n 1) || true
  if [[ $2 == window ]]; then
    if [[ -n $anr_open ]]; then return 0; fi
    anr_open=yes
  elif [[ -z $line || $line == "$anr_told" ]]; then
    return 0
  fi
  anr_told=$line
  fail "$1: the app is not responding"
  echo "Reason, and who used the processor"
  adb logcat -d -b system -v threadtime | tr -d '\r' |
    LINE=$line awk 'length(ENVIRON["LINE"]) && $0 == ENVIRON["LINE"] { on = 1 } on && /ActivityManager/ && n++ < 45' || true
  adb shell dumpsys activity exit-info "$pkg" | grep -B 3 -A 6 'ANR' | head -n 40 || true
  # The system's own record of the threads is for root only; the emulator allows it.
  adb root || true
  adb wait-for-device
  trace=$(adb shell ls -t /data/anr | tr -d '\r' | grep '^anr_' | head -n 1) || true
  if [[ -z $trace ]]; then
    echo "No record in /data/anr"
    return 0
  fi
  adb shell cat "/data/anr/$trace" >"$out/$1-anr.txt" || true
  echo "Main thread when the app did not answer"
  grep -m 1 -A 70 '^"main"' "$out/$1-anr.txt" | awk 'NR > 1 && /^$/ { exit } { print }' || true
}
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
  echo "$said" | tee "$out/$player-$run-launch.txt"
  if [[ $said == *Error:* || $said != *"Status: ok"* ]]; then
    fail "$player: launcher failed"
    android_stuck no-start
  fi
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
    # One warning about a route prints every route there is.
    $5 == "W" && (/No route named/ || /ReactNativeJS: +\047[^\047]*\047( \])?,?\r?$/) { next }
    index($0, pkg) || ($3 in pid && $6 != "ActivityManager:") { print }
  ' "$log" "$log" | tail -n 80 || true
  echo "Focused window"
  adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp|mFocusedWindow' || true
}
# A start that shows nothing: the picture, the windows and what each thread does.
android_stuck() {
  local pid
  picture "$player-$run-$1" || true
  adb shell dumpsys window >"$out/$player-$run-$1-window.txt" || true
  echo "Windows"
  grep -E "Window #|mCurrentFocus|mFocusedApp|mDrawState|isOnScreen|SplashScreen|Splash Screen" "$out/$player-$run-$1-window.txt" | head -n 60 || true
  echo "Views"
  adb shell dumpsys activity "$pkg" | head -n 120 || true
  pid=$(adb shell pidof -s "$pkg" | tr -d '\r') || true
  [[ $pid =~ ^[0-9]+$ ]] || return 0
  # Another process's threads are for root only; the emulator's image allows it.
  adb root || true
  adb wait-for-device
  adb shell debuggerd -b "$pid" >"$out/$player-$run-$1-threads.txt" 2>&1 || true
  adb shell kill -3 "$pid" || true
  sleep 3
  adb shell 'cat /data/anr/trace_*' >"$out/$player-$run-$1-java.txt" 2>&1 || true
  echo "Main thread, native"
  head -n 60 "$out/$player-$run-$1-threads.txt"
  echo "Main thread, Java"
  grep -m 1 -A 45 '^"main"' "$out/$player-$run-$1-java.txt" || true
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
  not_responding "${1// /-}" log
}

install() {
  player=$1
  adb uninstall "$pkg" >/dev/null 2>&1 || true
  adb install -g "$apps/$player.apk" >/dev/null
}
starts() {
  local start_ms landing_ms deadline trace
  for run in cold warm; do
    if [[ $run == warm ]]; then adb shell am force-stop "$pkg"; fi
    anr_open=
    adb logcat -c
    start_ms=$(adb shell date +%s%3N | tr -d '\r')
    launch
    deadline=$((SECONDS + 120))
    trace="$out/$player-$run-start.txt"
    while :; do
      adb logcat -d -v raw -s ExpoStart:I >"$trace"
      if grep -q '^neon-start landing ' "$trace"; then break; fi
      if ((SECONDS >= deadline)); then
        cat "$trace"
        first_page "$trace" || true
        fail "$player $run: no signed-out screen"
        android_exit
        android_stuck no-landing
        exit 1
      fi
      sleep 0.5
    done
    cat "$trace"
    if ! first_page "$trace"; then status=1; fi
    landing_ms=$(awk '/^neon-start landing / {print $3; exit}' "$trace")
    echo "$player $run launch to signed-out layout: $((landing_ms - start_ms)) ms"
    picture "$player-$run-start"
    alive "$player $run start"
  done
}
gallery() {
  local i
  link wisp-gallery
  for i in 01 02 03 04 05 06 07 08 09 10; do
    sleep 1
    picture "$player-gallery-$i"
    adb shell input swipe 540 1800 540 900 300
  done
  alive "$player gallery"
}
measure() {
  local round=$1 i
  adb shell am force-stop "$pkg"
  anr_open=
  adb logcat -c -b main
  link measure
  sleep 5
  # Pictures cost frames: only in the first round, which the numbers leave out.
  if [[ $round == 1 ]]; then
    for i in $(seq -w 1 30); do
      picture "$player-measure-$i"
      sleep 1
    done
    sleep 25
    picture "$player-visit-sheet"
  else
    sleep 68
  fi
  adb logcat -d -v raw -s ExpoMotion:I >"$out/$player-round-$round.txt"
  # A tick draws in the canvas it has: twenty more of the ring's size are canvases moved and emptied.
  echo "$player round $round, new canvases by size:"
  { adb logcat -d -v raw -s SkiaTextureView:I | tr -d '\r' | grep 'TextureAvailable' | sort | uniq -c; } || true
  if ! report "$out/$player-round-$round.txt"; then fail "$player round $round: incomplete report"; fi
  alive "$player round $round"
}
# A slow runner makes both players slow; only the app makes native lose against
# Skia. Trial 4 drew a Wisp frame with Skia in 450 ms: the measure of the machine.
compare() {
  echo "Medians in ms, mean of rounds 2 and 3"
  awk '
    FNR == 1 { section = ""; player = FILENAME ~ /native-round/ ? "native" : "skia" }
    /^First Today frame:/ { section = "First Today"; add("frame", $4) }
    /^Overall ·/ { section = "" }
    /^(Wisp|Scroll|Pencil|Sheet) ·/ { section = $1 }
    /^Median / { add("frame", $2) }
    /^UI input/ && match($0, /Median [0-9.]+/) { add("main thread", substr($0, RSTART + 7, RLENGTH - 7)) }
    function add(kind, ms) {
      if (section == "") return
      sum[section, kind, player] += ms
      count[section, kind, player]++
    }
    function mean(section, kind, player) {
      return count[section, kind, player] ? sum[section, kind, player] / count[section, kind, player] : 0
    }
    END {
      n = split("First Today,Wisp,Scroll,Pencil,Sheet", sections, ",")
      split("frame,main thread", kinds, ",")
      for (i = 1; i <= n; i++) for (k = 1; k <= 2; k++) {
        native = mean(sections[i], kinds[k], "native")
        skia = mean(sections[i], kinds[k], "skia")
        if (native && skia)
          printf "%s, %s: native %.1f, Skia %.1f, Skia / native %.2f\n", sections[i], kinds[k], native, skia, skia / native
      }
      wisp = mean("Wisp", "frame", "skia")
      if (wisp) printf "This machine takes %.2f times as long as in trial 4 (Wisp frame with Skia %.0f ms, then 450 ms)\n", wisp / 450, wisp
    }' "$out"/native-round-[23].txt "$out"/skia-round-[23].txt
}

# Native, Skia, native: the machine gets faster or slower while it runs, so
# native is measured on both sides of Skia. Its first round pays for a cold one.
install native
starts
gallery
measure 1
measure 2
adb logcat -d >"$out/native-log.txt" || true
install skia
starts
gallery
measure 1
measure 2
measure 3
adb logcat -d >"$out/skia-log.txt" || true
install native
# The first start after an installation is slower than the others.
run=again
anr_open=
launch
sleep 10
alive "native again start"
measure 3
adb logcat -d >"$out/native-again-log.txt" || true
compare
exit "$status"
