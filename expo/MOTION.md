# Expo motion

The Android player uses the display clock on API 29 and up.
It draws the mesh in Kotlin and sends a loop event only when requested.
On iOS the same poses use Swift and Metal. The player requests the display's maximum rate.
Android 24–28 and devices without a Metal pipeline use Skia.

The Linux Swift proof checks the same fixtures as the JVM proof.
The simulator workflow checks the native views and reports from the Today meter.
The GPU path still needs a Mac run and the phone comparison needs a real device.

The release build and fixture checks run here.
A real device still needs to show whether there are fewer late frames.
The emulator rejected the x86_64 image without KVM, even with acceleration disabled.

## Measure Today

Use the same phone, refresh rate, power mode and release settings for both builds.
Turn off Reduce Motion. Hold the **Today** heading and tap **Measure**.
The screen uses the live Today components, tab bar and Day route with a local 12-habit fixture.
It does not save a check-in or read a live habit list.

| Time    | Script                                                |
| ------- | ----------------------------------------------------- |
| 0–24 s  | Twelve Wisp clips, two seconds each                   |
| 24–32 s | Scroll down, up, down and up                          |
| 32–40 s | Ten ticks on the first habit. Reset each after 600 ms |
| 40–60 s | Open Day ten times. Close it after 1.6 s each time    |

Compare **Overall late %** over three runs per build.
Keep the worst frame, refresh rate, dropped reports and each section's median and p95.
Android counts frames over one refresh period using FrameMetrics total duration.
A missing report or a frame that never started can hide a stall.
The iOS meter uses display-link intervals. Compare results within one platform.

For a before build, keep the same measurement route and fixture.
On Android, set the player selection in Wisp.tsx to the Skia fallback for one local comparison build.
Then restore the native player and repeat.
This isolates the player change. The original ebc8633 route uses a different script and cannot give a like-for-like Today comparison.

The optional 200 ms pause at 26 s tests the meter. Leave it off for comparisons.
The JVM meter test counted one late frame out of 41 and placed the 201 ms frame in Scroll.
That test feeds sample durations to the counter.

## Wisp proof

From the repository root, run the same 60 Hz steps with 1,000 warm-up ticks and 1,500 timed ticks.
The JavaScript run uses Bun with a small heap. The JVM run uses the same assets and clip schedule.
Both measure pose and mesh calculations only. They exclude on-screen drawing, transfers and layout.

| Clip           | Vertices | ebc8633 Bun median / p95 ms | Kotlin JVM median / p95 ms |
| -------------- | -------: | --------------------------: | -------------------------: |
| Sitting cheer  |    2,748 |               0.138 / 0.156 |              0.044 / 0.053 |
| Crawling crawl |    3,027 |               0.139 / 0.157 |              0.042 / 0.049 |
| Hanging climb  |    2,290 |               0.079 / 0.092 |              0.025 / 0.026 |

The current fallback under the same Bun script gave 0.135 / 1.771, 0.144 / 0.248 and 0.080 / 0.150 ms.
The runs use different runtimes and the p95 varied under concurrent build load.
They cannot predict Hermes or phone frame time.

The Kotlin proof checked 84 fixture frames with maximum absolute error 0.0005.
It also checked clip switches, reduced motion, hill poses and hidden parts.
The old player ran one frame worklet, one mesh mutation and one reaction with four array updates per moving puppet frame.
On API 29+ the native player does zero JavaScript mesh updates per frame.
These counts come from the two render paths.

```sh
git show ebc8633:expo/src/puppet.ts > expo/puppet-before.ts
taskset -c 80-95 nix develop .#expo -c bun --smol expo/modules/puppet/test/bench.ts expo/puppet-before.ts
taskset -c 80-95 nix develop .#expo -c bun --smol expo/modules/puppet/test/bench.ts
```

For the JVM proof, set the classpath to the org.json 20180813 jar from Gradle.

```sh
taskset -c 80-95 nix develop .#expo-android -c kotlinc expo/modules/puppet/android/src/main/java/trial/puppet/Engine.kt expo/modules/puppet/test/Proof.kt -cp "$json_jar" -include-runtime -d build/puppet.jar
taskset -c 80-95 nix develop .#expo-android -c java -cp "build/puppet.jar:$json_jar" trial.puppet.ProofKt
```

The optimized Swift 6.4.2 build on Linux passed all 84 frames, clip switches, still poses, hill and hidden parts.
The largest coordinate error was 0.0005 to nine decimal places.
Median and p95 tick times in milliseconds were 0.198 / 0.212 for cheer, 0.219 / 0.235 for crawl, 0.219 / 0.235 for the awake hill and 0.155 / 0.169 for climb.
These times cover the engine alone.

```sh
mkdir -p build
taskset -c 80-95 nix shell --impure --expr 'let f = builtins.getFlake (toString ./.); in f.inputs.nixpkgs-expo.legacyPackages.x86_64-linux.swift' -c swiftc -swift-version 5 -O expo/modules/puppet/ios/Engine.swift expo/modules/puppet/test/Proof.swift -o build/ios-puppet-proof
taskset -c 80-95 build/ios-puppet-proof
```

## Device checks

- Scroll Today out of view, change tabs, open Day and Visit, cover them with a sheet and background the app. Check that the visible puppet resumes at the same pose.
- Tap while a button shrinks or moves. Check the signs, pencil, Done header, tab bar, pills and sheet actions.
- Swipe both ways, cancel a drag, reorder tied habits and tick one. Repeat with Reduce Motion.
- Check the sign-in bubble against Wisp's head and the gallery fade between poses.
- Compare the status and tab bars on Android 31+ and the tinted fallback on older Android.

## Animation comparison

Flutter paths refer to lib/ and packages/puppet/lib/. Expo before refers to ebc8633.
Durations are in milliseconds unless marked. Glass means cubic (0.22, 1, 0.36, 1).
Native transitions, device-dependent values and remaining differences are called out in the last column.

### Today and Wisp

| Animation         | Flutter file and values                                                                                                     | Expo before                                         | Now                                                                                                                |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Section reveal    | dashboard_view.dart:1123, glass.dart:478. 50 × min(index, 6) lead, 480 Glass fade, non-slivers rise 14 px                   | Immediate                                           | Shared timeline by section. Empty and visit share an entrance. The footer groups Plan and safety nets              |
| Undo              | dashboard_view.dart:1162,2679. 220 linear, fade and rise 30% of height, 3 px line shrinks over 5 s                          | Immediate, no line                                  | Measured entry and exit, line holds under Reduce Motion                                                            |
| Done today        | dashboard_view.dart:681,1300. Chevron turns half a circle in 220. Scroll up to 40% in 480 Glass only below the mark         | Swapped glyph, always scrolled                      | Animated chevron and threshold. FlashList uses native scroll timing                                                |
| Status bar        | dashboard_view.dart:1221. Fade 220 when scrolled                                                                            | Instant                                             | 220 linear fade. Blur mounted only when needed                                                                     |
| Add habit         | dashboard_view.dart:3062. 180 Glass, fade and move 10 px                                                                    | Same distance, default curve                        | Glass curve, immediate under Reduce Motion                                                                         |
| Dashboard presses | glass.dart:549, dashboard_view.dart:1278, visit_card.dart:315, today_top.dart:466. 220 Glass, Done and visit .98, signs .96 | Static                                              | Gesture-handler targets and shared press curve                                                                     |
| Loading Today     | dashboard_view.dart:578. AppLoader                                                                                          | Static logo                                         | Butterfly loop                                                                                                     |
| Empty Today       | dashboard_view.dart:3326. Alternate wave and dream on loop, hide butterfly                                                  | One switch, butterfly drawn                         | Repeat and hide; pause when covered                                                                                |
| Top reveal        | today_top.dart:291,371. Once loaded, wait for greeting or 1500, fade branch and sign 220                                    | Instant                                             | 220 linear. No separate asset-ready signal from the native player                                                  |
| Top Wisp          | today_top.dart:299. Swing until done, nap after completion. Branch tiles stay fixed                                         | Same clips                                          | Same, cached branch. Separate butterfly and branch parts hidden                                                    |
| Tag scan          | tag_check_in_sheet.dart:297. Pulse while scanning, 1650 easeOut, radius 32→48, opacity .3→0                                 | Quad ease-out                                       | Flutter cubic, stop when hidden                                                                                    |
| Progress ring     | theme/glass.dart:439. Changes over 480 Glass                                                                                | Same                                                | Same, snap for Reduce Motion                                                                                       |
| Clip changes      | puppet.dart:644,653. 350 smoothstep from current pose. Undriven parameters return to rest. Only hanging resumes             | Every pose kept all parameters and resumed old time | Restart sitting and crawling. Hanging holds undriven controls and continues from stored phase                      |
| Loop              | puppet.dart:631. Loop crossing only, notify on completion                                                                   | Could notify on first resumed frame                 | Compare time before and after each tick. Native event only when subscribed                                         |
| Pose change       | widgets/wisp.dart:104. Crossfade 300                                                                                        | Instant remount                                     | Fade both players. Reduced motion swaps instantly                                                                  |
| Hanging edges     | widgets/wisp.dart:233. Fade outer 7% of each end                                                                            | Hard cut                                            | Mask in Canvas and Skia                                                                                            |
| Pausing           | puppet.dart:631, dashboard_view.dart:1134. Freeze under TickerMode, reduced motion shows rest                               | Hidden views ticked or reset                        | Screen focus, app state, sheet coverage and native visible bounds. Skia has no general viewport check beyond Today |
| Reduced motion    | puppet.dart:631, wisp_hill.dart:431. Static rest poses and purposeful cheer                                                 | Static rest on every pause                          | Separate paused and still flags. Cheer samples 1.1 s                                                               |

### Habit rows and pencil

| Animation     | Flutter file and values                                                                                                                       | Expo before                                                        | Now                                                                                                                                                                  |
| ------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Swipe stretch | dashboard_view.dart:1912. Beyond 84 px, 18% of outward travel, capped at 90.                                                                  | Recomputed from 84 on every frame.                                 | Uses the current offset and finger delta.                                                                                                                            |
| Swipe settle  | dashboard_view.dart:1879–1934. Past 32 px opens to ±84. 100–170 ms by distance and speed, cubic (.22,1,.36,1). Cancel uses zero speed.        | Fixed 160 ms, overwritten on reveal. Cancel restored the old side. | One velocity-based settle. Disabled rows close instantly. Reduce Motion snaps.                                                                                       |
| Action pill   | dashboard_view.dart:1966, 2148. Edge scale .55→1 over 84 px. Label fades at 18–60 px. Tap after settle.                                       | Full pill on release, immediately tappable.                        | Both sides follow the finger. The 84 px target opens on settle. Reduce Motion shows the full pill.                                                                   |
| Swipe lift    | dashboard_view.dart:1966. Exposed corners to 24 px and shadow to .19 light or .68 dark over 22 px. Bleed 6 px.                                | All corners rounded together, no shadow or bleed.                  | Exposed side rounds and lifts. Shadow off under Reduce Motion. Android uses elevation.                                                                               |
| Swipe content | dashboard_view.dart:2069–2129. Edit trails 24%. Tick and streak fade at 8–48 px. Narrow Skip masks the last 16 px.                            | Tick and inline streak faded.                                      | Added Edit trail, stacked streak fade and a 16 px paper gradient on narrow Skip.                                                                                     |
| Row fold      | dashboard_view.dart:786, 1470. Wait 900 ms, clip height over 220 ms easeInOut and fade linearly. Remove after 260 ms.                         | 260 ms scaleY and opacity. Reduced motion skipped the wait.        | Height and opacity run separately. Reduce Motion snaps after the wait.                                                                                               |
| Reorder lift  | dashboard_view.dart:1410, 1503. Flutter reorderable_list.dart:1560. Scale 1→1.03 over 250 ms easeOut. Medium impact on start.                 | Finger translation only.                                           | Lift and shadow follow the drag. Reduce Motion skips both.                                                                                                           |
| Reorder slot  | dashboard_view.dart:1422. Selection click at measured row centers. Flutter reorderable_list.dart:1339. Neighbors shift over 250 ms easeInOut. | Rounded travel on release.                                         | Selection on slot change. List frozen and moves limited to tied habits. Uses the dragged row's height. Variable heights and animated neighbor gaps remain different. |
| Reorder drop  | dashboard_view.dart:1527. Flutter reorderable_list.dart:1659. Light impact, reverse lift to the slot.                                         | Snapped back before moving.                                        | Eases to the slot as lift reverses. Cancel restores the row. Today locks scrolling during the drag and supplies the drop callback.                                   |
| Pencil press  | dashboard_view.dart:2527, pencil_tick.dart:58, 147. 120 ms ease, 1 px down, scale .97. Hold for busy or done.                                 | 80 ms in, 140 ms out, fixed shadow on done.                        | Matched timing, held press, fading shadow and inset shades.                                                                                                          |
| Saving arc    | dashboard_view.dart:2458, pencil_tick.dart:240. After 300 ms, lines at .3, 28 px arc spins once per second.                                   | ActivityIndicator replaced the tick.                               | Keeps the pencil. Arc stays still under Reduce Motion.                                                                                                               |
| Tick stroke   | dashboard_view.dart:1582, pencil_tick.dart:254. 550 ms ink on open→done, first 300 ms cubic (.33,1,.68,1).                                    | Same stroke. Busy remount could skip drawing.                      | Keeps the same tick through saving. Initial done rows show full ink.                                                                                                 |
| Wash fill     | pencil_tick.dart:206. Opacity 120–420 ms ease, scale .3→1 over 120–500 ms cubic (.22,1,.36,1).                                                | Linear opacity and scale.                                          | Matched both curves and added the top shade.                                                                                                                         |
| Wash edge     | pencil_tick.dart:223. Opacity 300–550 ms ease.                                                                                                | Linear.                                                            | Ease over the same interval.                                                                                                                                         |

### Day, visit and celebrations

| Animation             | Flutter file and values                                                                        | Expo before                                        | Now                                                                                          |
| --------------------- | ---------------------------------------------------------------------------------------------- | -------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| Day and Visit opening | day_sheet.dart:703, visit_sheet.dart:20. Modal sheets                                          | Native form sheets                                 | Native form sheets. Platform timing varies                                                   |
| Day initial scroll    | day_sheet.dart:796. Week or circle, 250 ms, easeOutCubic                                       | Circle only, native timing                         | Both targets, once, cubic (.215,.61,.355,1). Instant with reduced motion                     |
| Day ↔ full list       | day_sheet.dart:909. 260 ms, 40→0 px, opacity .4→1, cubic (.22,1,.36,1)                         | 180 ms fade into list only                         | Both ways, same values. Instant with reduced motion                                          |
| Day flight            | day_sheet.dart:748,1533. 300 ms wait, 2700 ms flight, 111 frames, 11 beats                     | Same path. Scrolling could restart it              | Once per opening, above scroll content. Landing follows scroll                               |
| Day landing tap       | day_sheet.dart:811. Light at 3000 ms                                                           | JS timer                                           | Light at the flight clock crossing 3000 ms                                                   |
| Today card dip        | day_sheet.dart:1138. 2940–3500 ms, easeOut, y 0/6/−3/0, degrees −3/−8/0/−3                     | Same                                               | Same                                                                                         |
| Butterfly squash      | day_sheet.dart:1176. Same dip, x scale 1/.6/1/1 around 14%/110%                                | Centre pivot                                       | Nested transform at 14%/110%                                                                 |
| Perfect-week hops     | day_sheet.dart:1122. −7 px, 3500 + 75n ms, 320 ms, easeInOut                                   | Same timing, different easing                      | Cubic (.42,0,.58,1)                                                                          |
| Day flutter           | day_sheet.dart:825,1169. Rest after 3700/4400 ms, then 6 s quiet and 1300 ms flutter           | Same, restarted by scroll                          | Same cycle. A list left open can interrupt a flutter on return                               |
| Day Wisp              | day_sheet.dart:989. Pause during flight and flutters                                           | Reset to rest pose                                 | Paused from the flight clock. The wrapper forwards paused                                    |
| Visit flight          | visit_sheet.dart:121,430. 350 ms wait, 2100 ms loop, 9 beats                                   | Same loop, screen offsets inside tilted page       | Corrected offsets for −3° page tilt. Reduced motion lands immediately                        |
| Visit Wisp            | visit_sheet.dart:206. Pause through 2450 ms                                                    | Reset to rest pose, JS timer                       | Resume on animation completion. The wrapper forwards paused                                  |
| Daily landing         | visit_card.dart:414, today_top.dart:303. 2500 ms, 8 beats, touchdown at 96%                    | Top centre y 82, radii 110/68, both tilts negative | Centre y 85, radii 113/71, opposite tilts for sign and card                                  |
| Count and tap         | visit_card.dart:257. Count at 2400 ms, light tap at 2500 ms                                    | Both at 2500 ms                                    | TodayTop.tsx now uses separate timers at 2400 and 2500 ms                                    |
| Confetti              | today_top.dart:544. 28 pieces, 1400 ms, easeOut rise, 150t² fall, random start, fade final 30% | Cubic rise, zero start angle                       | Centred pieces, easeOut rise, seeded spins. JavaScript and Dart seeds yield different throws |
| Perfect-week flight   | flight.dart:49,180. 1300 ms, open at 160 ms, aspect 122/105 then 640/514                       | 10 ms steps, shared image bounds                   | Interpolated frames, separate image ratios                                                   |
| Lift-off              | flight.dart:215. Retry after 300 ms under sheets. Reduced motion gives medium buzz only        | Immediate flight or success buzz                   | Waits for focus and sheet clearance. Reduced motion gives medium impact only                 |
| Wing taps             | flight.dart:149. Five beats, y > 0, strength .3→.08                                            | Light on every beat                                | Filtered by y. Expo uses fixed light intensity                                               |

### Sign-in and loader

| Animation            | Flutter file and values                                                                                          | Expo before                                    | Now                                                                                                                                                    |
| -------------------- | ---------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Signed-out notice    | `sign_in_view.dart:173` height 0 ↔ text + 12, 250 ms easeOut, 4 s hold                                           | Instant height change                          | Measured height, 250 ms cubic (0,0,.58,1) both ways, 4 s hold                                                                                          |
| Email and code slide | `email_sign_in_view.dart:76` 280 ms, full width, in easeOutCubic, out easeInCubic                                | Instant swap, landing during send              | Hold email during send. Both pages slide left for code, right for email, with Flutter curves                                                           |
| Loader fade          | `app_loader.dart:90` 300 ms delay then 200 ms easeOut                                                            | Default quad curve, skipped with Reduce Motion | Cubic (0,0,.58,1), including Reduce Motion                                                                                                             |
| Loader lean          | `app_loader.dart:117` 3200 ms loop, first 80% leans 1.2° and stretches 1.8%                                      | Matched                                        | Same, held at rest with Reduce Motion                                                                                                                  |
| Butterfly flight     | `app_loader.dart:119` first 80% of loop, x = 10 sin θ + 4 sin 2θ, y = −13(1 − cos θ), turn ±14°, scale 1–1.25    | Matched                                        | Same path and centre pivot                                                                                                                             |
| Wing beat            | `app_loader.dart:126,164` 11 beats to 50%, one to 70% at rest, 33° axis through (21%,80%)                        | Centre pivot                                   | Nested squash at (21%,80%)                                                                                                                             |
| Crest glide          | `email_sign_in_view.dart:249`, `wisp_hill.dart:211` keyboard top − 20, form clearance, 60 ms time constant       | Fixed inside scroll content                    | Behind form, 60 ms exponential glide capped at 600 ms. Keyboard updates use settled native events and Android window size                              |
| Look up and rest     | `wisp_hill.dart:163` smoothstep 420 ms awake, 600 ms rest                                                        | Same timing, code focus stayed on              | Focus and blur drive both steps. Current players start at the initial pose                                                                             |
| Blink and flaps      | `wisp_hill.dart:68,431` blink every 3.7 s, 700 ms flaps at 0.2 and 1.9 s                                         | Matched                                        | Existing puppet motion                                                                                                                                 |
| Bubble pop           | `wisp_hill.dart:185,481` wait 260 ms, then 200 ms linear opacity and cubic scale .86 → 1 from tail               | Text swaps instantly, pivot at left centre     | Tail pivot (−8,18), fresh pop on word or error change. Initial word waits 260 ms after form measurement, Flutter starts immediately if already visible |
| Bubble fade          | `wisp_hill.dart:490` 140 ms linear at full scale, immediate hide on cheer                                        | Shrunk while fading, could lose a new word     | Full scale, fresh delayed pop after interruption, immediate hide on cheer                                                                              |
| Bubble tracking      | `wisp_hill.dart:500` head bone (676,190), offset (+12,−20), 12 px right margin                                   | Fixed anchor, 4 px high                        | Native draw and fallback follow the head, clamped to the right margin. Check on device                                                                 |
| Cheer                | `wisp_hill.dart:443`, `email_sign_in_view.dart:1033` 300 ms linear crossfade to .94, hold until sign-in finishes | Forced end after 300 ms                        | Same crossfade, held during verification and sign-in, released when busy ends or another prompt appears                                                |

### Shared controls and routes

| Animation            | Flutter file and values                                                                                                                                               | Expo before                                | Now                                                                                                             |
| -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------ | --------------------------------------------------------------------------------------------------------------- |
| Press scale          | `theme/glass.dart:546` · 220 Glass, scale 0.97                                                                                                                        | Same                                       | Shared press timing also drives tabs                                                                            |
| Row press            | `widgets/glass_list.dart:290` · 0.98                                                                                                                                  | 0.98                                       | Same                                                                                                            |
| Text button press    | `widgets/glass_list.dart:436` · 0.94                                                                                                                                  | 0.94                                       | Same                                                                                                            |
| Pill press           | `widgets/glass_list.dart:691` · 0.94                                                                                                                                  | 0.94                                       | Same                                                                                                            |
| Icon press           | `widgets/glass_page.dart:344` · 0.92                                                                                                                                  | 0.92                                       | Same                                                                                                            |
| Tab press            | `widgets/glass_tab_bar.dart:63` · 0.94                                                                                                                                | Static                                     | Icon, badge and label scale together. Hit area stays full size                                                  |
| Paper button press   | `widgets/paper_button.dart:96,161` · 120 linear, 1.5 px dip, 5% black tint, shadow tween, rim off. Provider fills hold                                                | Instant dip and shadow, fixed fill         | Timed dip and tint, shadow crossfade, instant rim. Provider fills hold                                          |
| Details chevron      | `widgets/error_card.dart:755` · 180 linear, half turn                                                                                                                 | Instant                                    | 180 linear, 0–180°                                                                                              |
| Sky drift            | `theme/glass.dart:143,293` · 40 s, 600 steps, phase offset 1.7 rad per glow. X ±8% width, Y ±6% height                                                                | One shared translation, reset on pause     | Independent cached glows. Pause and resume at the same phase                                                    |
| Sky radius           | `theme/glass.dart:314` · 1 + 0.08 sin(1.3k) around each centre                                                                                                        | Scaled around screen centre                | Each glow scales around its own centre                                                                          |
| Ring progress        | `theme/glass.dart:436` · initial value immediately, changes 480 Glass                                                                                                 | Swept from zero on mount                   | Starts at clamped value. Changes use 480 Glass                                                                  |
| Large title          | `widgets/glass_page.dart:143,220` · rises with header, fades over 56/1.8 px                                                                                           | Scrolls up, fades over 31 px               | Exact fade range. Title stays in scroll content                                                                 |
| Bar and small title  | `widgets/glass_page.dart:147` · opacity 0–1 over 28–56 px. Modal solid                                                                                                | Same                                       | Same. Blur mounts above 28 px or for modals                                                                     |
| Sheet entry          | `widgets/glass_modal.dart:124`, `material/bottom_sheet.dart:27` · 250, cubic (0, 0, 0.2, 1)                                                                           | Native slide                               | Measured sheet height, 250 with Flutter curve                                                                   |
| Sheet exit           | `material/bottom_sheet.dart:28,695` · 200, reversed entry curve                                                                                                       | Removed immediately                        | Mounted through 200 reverse. Result resolves on close                                                           |
| Sheet scrim          | `material/bottom_sheet.dart:1109`, `widgets/routes.dart:1869` · black54, ease (0.25, 0.1, 0.25, 1)                                                                    | Static black33                             | Fades with sheet progress to black54                                                                            |
| Sheet drag           | `material/bottom_sheet.dart:301,731` · follows finger, closes past half height or above 700 px/s, fling physics                                                       | Grabber only, 60 px or 800 px/s            | Tracks finger and uses Flutter thresholds. Grabber only, timed exit after fling                                 |
| Toast entry          | `widgets/glass_modal.dart:88`, `widgets/error_card.dart:435`, `material/snack_bar.dart:28` · 250 height (0.77, 0, 0.175, 1), opacity 100–150 (0.6, 0.04, 0.98, 0.335) | Instant                                    | Clipped rise and interval fade. Host keeps the 4 s hold or supplied duration                                    |
| Toast exit           | `material/snack_bar.dart:585,858` · 250 reverse fade, full height                                                                                                     | Instant                                    | Full height and reversed fade. Replacement swaps immediately                                                    |
| Tab switch           | `features/dashboard/dashboard_view.dart:574` · instant IndexedStack                                                                                                   | JS tabs                                    | Instant                                                                                                         |
| Root switch          | `features/root/root_view.dart:17` · instant                                                                                                                           | Gate animation none                        | Same                                                                                                            |
| iOS push and pop     | `cupertino/route.dart:155,533` · 500 horizontal slide, fastEaseInToSlowEaseOut and flipped reverse, parallax                                                          | Native stack                               | Native timing and parallax need device verification                                                             |
| Android push and pop | `material/page_transitions_theme.dart:365,470` · 450 fade and quarter-width slide. Predictive gesture uses shared-element transition                                  | Native stack                               | Native timing and predictive back need device verification                                                      |
| iOS task modal       | `widgets/glass_modal.dart:12`, `cupertino/sheet.dart:479,816` · 500 slide up, underlying page scales to 0.9165, sinks 7%, dims 10%                                    | Full-screen modal                          | Native page sheet on iPhone, full page on Android. A swipe down with answers asks first. Timing is the system's |
| Android task modal   | `widgets/glass_modal.dart:20` · fullscreenDialog, default Material transition                                                                                         | Full-screen modal                          | Native presentation. Verify transition on device                                                                |
| Day and visit routes | `features/dashboard/day_sheet.dart:704`, `features/visit/visit_sheet.dart:23` · Material bottom sheets                                                                | Native form sheets, 85% and fit to content | Native detents and timing remain platform-dependent                                                             |

### Other screens

| Animation                        | Flutter file and values                                                                                                                                | Expo before                                      | Now                                                                                                               |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------- |
| Vacation swipe                   | vacation_list_view.dart:411. Dismissible end to start, threshold .4, 200 linear movement scaled by distance, confirm after full slide, reverse if kept | Prompt during snap-back                          | Worklet drags and settles before prompting. Fling threshold 700 px/s. A kept row returns in 200 ms                |
| Weekday buttons                  | `habit/flow_widgets.dart:174` · 220 Glass, fill glass to accent                                                                                        | Instant                                          | Same timing and curve. First build shows the saved state                                                          |
| New-habit panel enter            | `habit/flow_widgets.dart:903` · 220 Glass; scrim fades with it; panel opacity 0.3 to 1, rise 12 to 0 px                                                | Shared glass sheet, 250 ms slide                 | Inline `PanelHost` in the same route, same values. The page takes no tap, focus or screen reader while it is open |
| New-habit panel exit             | `habit/flow_widgets.dart:903` · 220 linear fade of scrim and panel                                                                                     | Sheet 200 ms slide                               | 220 linear fade, then unmounts                                                                                    |
| New-habit Back with a panel open | `habit/create_habit_view.dart:412` · closes the panel first                                                                                            | Asked to discard or left the screen              | Closes the panel first                                                                                            |
| New-habit Discard press          | `habit/create_habit_view.dart:1204` · 0.97                                                                                                             | 0.94                                             | 0.97                                                                                                              |
| New-habit header Back and Close  | `habit/create_habit_view.dart:1002,1029` · 0.97                                                                                                        | 0.94 and 0.92                                    | 0.97 on both controls                                                                                             |
| Habit picture button press       | `habit/habit_picture_picker.dart:137` · 0.96                                                                                                           | 0.97                                             | 0.96                                                                                                              |
| Habit picture fold               | `habit/habit_picture_picker.dart:97` · grid folds inline; scrolls into view 220 Glass; back to the button on close                                     | Separate `habit-picture` page, no fold or scroll | Folds inline under the name. Scrolls 220 Glass to the grid, and back to the picture                               |
| Stake keypad press               | `habit/stake_sheet.dart:150` · 0.94                                                                                                                    | 0.97                                             | 0.94                                                                                                              |
| Time wheel tap                   | `habit/time_panel.dart:477` · 200 easeOut                                                                                                              | Native scroll animation                          | 200 easeOut via UI scroll. Drag cancels the tween                                                                 |
| Panel text links                 | `habit/flow_widgets.dart:302,804,839` · 0.97                                                                                                           | 0.94                                             | 0.97 on time and charity panel text links                                                                         |
| Plan card selection              | `subscription/plan_looks.dart:358` · 220 linear; border 1 to 2.5, padding 14 to 12.5 and 12 to 10.5, gradient tint                                     | Instant                                          | One 0 to 1 value over 220 linear drives border, padding and tint. Radio and Wisp still swap at once               |
| Plan hint Not now                | `subscription/plan_hint.dart:185` · no press scale                                                                                                     | 0.94                                             | No press scale                                                                                                    |
| Plan stage Not now               | `profile/plan_stage.dart:201` · 0.94                                                                                                                   | No scale                                         | 0.94                                                                                                              |
| Card consent overlay             | `payment/consent_service.dart:203` · 150 linear fade of scrim and card                                                                                 | `Modal animationType="fade"`, platform timing    | `animationType="none"` plus 150 linear opacity on scrim and card                                                  |
| Watcher checkbox                 | `friends/friend_watcher_sheet.dart:381` · 220 linear; fill to accent, ring 2 to 0                                                                      | Instant                                          | Same                                                                                                              |
| Activity checkbox                | `strava/activity_chooser.dart:167` · 22 px box, 220 linear fill and border colour                                                                      | Native switch                                    | Same box and tween                                                                                                |
| Stop using Strava                | `strava/strava_proof_tile.dart:254` · 0.9                                                                                                              | 0.94 text button                                 | Shared 220 ms press, 0.9                                                                                          |
| Charity results dim              | `charity/charity_finder.dart:282` · 220 linear, 1 to 0.45                                                                                              | Instant                                          | Same                                                                                                              |
| Charity chip press               | `charity/charity_finder.dart:334` · 0.96                                                                                                               | No scale                                         | 0.96                                                                                                              |
| Inbox row press                  | `inbox/inbox_view.dart:274` · 0.98                                                                                                                     | Instant 0.98                                     | Shared press timing, 0.98                                                                                         |
| Visit row press                  | `visit/visit_card.dart:315` · 0.98                                                                                                                     | Instant 0.98                                     | Shared press timing, 0.98                                                                                         |
| Appearance control               | `profile/profile_view.dart:770` · 220 Glass; fill and shadow fade in                                                                                   | Instant                                          | Same timing and curve. Press scale 0.97 added                                                                     |
| Flight demo take-off             | `dev/flight_demo_view.dart:44`, `visit/flight.dart:140` · first frame, removed at 1300                                                                 | 100 ms delay, removed at 1400                    | First frame with a measured sign, removed at 1300                                                                 |
| Wisp gallery                     | `widgets/wisp.dart:104`, `puppet.dart:703` · clip blend 350 smoothstep, pose crossfade 300 linear                                                      | `key={clip}` remounted on every change           | Key removed. Wisp crossfades pose 300 linear; clips blend 350 in both players                                     |
| Circles (quest)                  | `quest/quest_scaffold.dart:431,492` · 180 linear; `quest/wisp_board.dart:48` · 5 s sway                                                                | No Expo feature                                  | Outside this port                                                                                                 |
