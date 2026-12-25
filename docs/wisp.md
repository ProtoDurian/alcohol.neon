# Wisp, animated

Wisp the sloth can sit, crawl and hang, with 12 animations. It is one line of Flutter:

```dart
import 'package:alcohol_neon/widgets/wisp.dart';

const Wisp(WispClip.wave, width: 220)
```

**See them all:** open the dev menu (7 taps on the logo on the sign-in screen), then **Wisp animations**. Or in a browser: <https://diene-wisp-rig.pages.dev>.

## The animations

| Pose     | `WispClip`                                                       |
| -------- | ---------------------------------------------------------------- |
| Sitting  | `daydream`, `butterflyFlight`, `wave`, `sway`, `cheer`, `sleepy` |
| Crawling | `crawl`, `lookAround`, `crawlNap`                                |
| Hanging  | `climb`, `swing`, `hangNap`                                      |

## Good to know

- **Changing animation:** pass another `WispClip`. The same pose blends smoothly; another pose fades across.
- **Play once, then go back:** every clip loops. Use `onLoop`:

  ```dart
  Wisp(
    _cheering ? WispClip.cheer : WispClip.daydream,
    onLoop: () => setState(() => _cheering = false),
  )
  ```

- **Show it with no wait:** call `Wisp.preload(WispPose.sitting)` a screen earlier. Until a pose has loaded, its space stays empty but the right size.
- **Reduce Motion:** Wisp holds still by itself.
- **Screen readers:** Wisp reads as "Wisp the sloth". Pass `semanticLabel: null` when it is only decoration.
- **Size:** all three poses add about 0.6 MB to the download. A loaded pose uses about 5 MB of memory and stays loaded.
- **Crawling faces right only.** The ground slides past; Wisp stays in place.
- **A branch across the screen** (Today's top): hang Wisp with `hide: Wisp.branch` and put `WispBranch` behind him; it draws his branch still, as long as its space.

## Where things are

| Path                    | What                                                           |
| ----------------------- | -------------------------------------------------------------- |
| `lib/widgets/wisp.dart` | The widget to use                                              |
| `packages/puppet/`      | The engine. It knows nothing about Wisp, so any app can use it |
| `assets/puppets/`       | Wisp's pictures and movement. **Generated, do not edit**       |
| `tools/wisp/`           | The paintings and the scripts that make those files            |

## Change an animation

Edit the keyframes in `tools/wisp/live/moves.ts` (sitting), `crawl/moves.ts` (crawling) or `crawl/hang-moves.ts` (hanging), then:

```bash
nix shell nixpkgs#bun nixpkgs#imagemagick nixpkgs#resvg -c tools/wisp/build.sh
flutter test test/puppet_test.dart
```

A new clip also needs a line in `WispClip`. The test fails if you forget.

To look at it without a phone (needs Google Chrome): `cd tools/wisp && bun install`, then `BODY=wisp-crawl bun render.ts sheet crawl` writes 12 frames to `out/`. `BODY` is `wisp-live`, `wisp-crawl` or `wisp-hang`.

## Rules we learnt

- Never build a pose from cut-out pieces of the original painting. It looks creepy. Use one whole painting per pose, matched in colour.
- Each limb is one bending sheet, never two stiff pieces.
- Keep the mouth closed.
