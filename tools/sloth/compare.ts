// bun compare.ts <flutter folder> <expo folder> [scene,…|name*|all] [-v]: how far each sloth is from Flutter's.
import { readdir } from 'node:fs/promises';
import { join } from 'node:path';

type Box = {
  kind: string;
  pose?: string;
  clip?: string;
  time?: number;
  opacity: number;
  x: number;
  y: number;
  w: number;
  h: number;
  controls?: Record<string, number>;
};
const [flutter, expo, only = 'all', loud] = process.argv.slice(2);
const wanted = (name: string) =>
  only === 'all' ||
  only
    .split(',')
    .some(n => (n.endsWith('*') ? name.startsWith(n.slice(0, -1)) : n === name.replace(/-(light|dark)$/, '')));
const seen = (b: Box) => b.opacity > 0.02;
const round = (n: number) => Math.round(n * 10) / 10;
const place = (b: Box) => `${[b.x, b.y, b.w, b.h].map(round).join(' ')}`;
const apart = (a: Box, b: Box) =>
  Math.max(Math.abs(a.x - b.x), Math.abs(a.y - b.y), Math.abs(a.w - b.w), Math.abs(a.h - b.h));
// A pose is the same moment when every control is; one frame later each has moved a little.
const pose = (a: Box, b: Box) =>
  Math.max(0, ...Object.keys(a.controls ?? {}).map(k => Math.abs((a.controls?.[k] ?? 0) - (b.controls?.[k] ?? 0))));

let wrong = 0;
for (const scene of (await readdir(flutter)).sort()) {
  if (!wanted(scene)) continue;
  const read = async (from: string): Promise<Record<string, Box[]>> =>
    Bun.file(join(from, scene, 'boxes.json'))
      .json()
      .catch(() => ({}));
  const [theirs, ours] = [await read(flutter), await read(expo)];
  const faults: string[] = [];
  let far = 0;
  for (const time of Object.keys(theirs).sort((a, b) => Number(a) - Number(b))) {
    const left = (ours[time] ?? []).filter(seen);
    for (const want of theirs[time].filter(seen)) {
      const same = left
        .filter(b => b.kind === want.kind && b.pose === want.pose)
        .sort((a, b) => apart(a, want) - apart(b, want))[0];
      const name = want.pose ? `${want.pose}/${want.clip}` : want.kind;
      if (!same) {
        faults.push(`${time} missing ${name} at ${place(want)}`);
        continue;
      }
      left.splice(left.indexOf(same), 1);
      far = Math.max(far, apart(want, same));
      const notes = [];
      if (apart(want, same) > 2) notes.push(`at ${place(same)}, not ${place(want)}`);
      if (same.clip !== want.clip) notes.push(`plays ${same.clip}`);
      else if (want.controls && pose(want, same) > 0.12)
        notes.push(
          `moment ${same.time?.toFixed(2)} not ${want.time?.toFixed(2)} (pose off ${pose(want, same).toFixed(2)})`,
        );
      if (Math.abs(same.opacity - want.opacity) > 0.12) notes.push(`opacity ${same.opacity} not ${want.opacity}`);
      if (notes.length) faults.push(`${time} ${name} ${notes.join('; ')}`);
    }
    for (const extra of left)
      faults.push(`${time} extra ${extra.pose ? `${extra.pose}/${extra.clip}` : extra.kind} at ${place(extra)}`);
  }
  if (faults.length) wrong++;
  console.log(`${faults.length ? 'x' : '✓'} ${scene}  furthest ${round(far)}`);
  for (const fault of loud ? faults : faults.slice(0, 6)) console.log(`    ${fault}`);
  if (!loud && faults.length > 6) console.log(`    … ${faults.length - 6} more`);
}
console.log(`${wrong} scenes differ`);
