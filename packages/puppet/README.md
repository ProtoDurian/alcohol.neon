# Puppet: our own character animation engine

One small player, one file per character. The player knows nothing about any character, so a new mascot needs new files, not new code.

| Piece | What it is |
| --- | --- |
| `lib/puppet.dart` | Flutter player (plain Dart, no plugins) |
| `web/puppet.js` | Web player (WebGL, no dependencies). Same maths, used to make and preview animations |
| `<name>.puppet.json` + `<name>.webp` | A character: its data and its one picture |

## Use it

Web:

```js
import { createPuppet } from "./puppet.js";
const wisp = await createPuppet(canvas, await (await fetch("wisp-sitting.puppet.json")).json(), await (await fetch("wisp-sitting.webp")).blob());
wisp.draw(wisp.sample("wave", seconds));   // play a clip
wisp.draw({ turn: -1, armL: 90 });         // or pose it
```

Flutter:

```dart
final wisp = await PuppetData.asset('assets/puppets/wisp-sitting');
PuppetView(data: wisp, clip: 'cheer', onEnd: (_) {})   // changing clip blends; Reduce Motion holds still
```

## The file (`"puppet": 1`)

- `params`: the controls, each with `min`, `max`, `rest`, `label`.
- `clips`: `{ label, duration, once?, tracks }`. A track sets one param with `keys` ([seconds, value], smooth, never overshoots) and/or `osc` (a sine: `amp` keys, `hz`, `phase`).
- `bones`: parents first. `x, y` is the turning point. `rot` (degrees), `sx`, `sy`, `tx`, `ty` are drivers. `follow` moves a bone along with a point on another bone.
- `parts`: drawn in order. A mesh (`xy`, `uv`, `tri`) held by `bones` with `weights`; `morphs` push the mesh or its picture around; `opacity` is a driver. `like` + `mirror` reuses another part, flipped.
- **Driver**: a sum of terms. A term is `[number, [param], [param, curve], ...]`, all multiplied. A curve is straight lines between `[in, out]` points.
- `xy`, `uv` and morphs are base64 16-bit integers in 1/32 pixel; `tri` is base64 uint16; `weights` are base64 bytes, one per bone.

## Keep both players the same

`tools/wisp/build.sh` writes the web player's numbers to `test/fixtures/puppet/`, and `test/puppet_test.dart` in the app checks the Flutter player against them. Change the maths in one player and you must change it in the other.

## Not covered

No sound, no physics, no visual editor: clips are written as keyframes in code (see `tools/wisp/live/moves.ts`).
