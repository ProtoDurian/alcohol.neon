// Lifts the painted crawl pieces off their white paper. source/crawl/*.webp -> rig/crawl2/*.png (full size, soft edges). bun crawl/cut.ts
import { $ } from 'bun';
await $`mkdir -p out/tmp rig/crawl2`;
const W = 1536,
  H = 1024;
for (const n of ['body-b', 'limbs-c', 'hang-d', 'hangbody-e', 'branch-f']) {
  const s = new Uint8Array(
      await $`magick source/crawl/${n}.webp -resize ${W}x${H}! -alpha off -depth 8 rgb:-`.arrayBuffer(),
    ),
    out = new Uint8Array(W * H * 4),
    low = (i: number) => Math.min(s[i * 3], s[i * 3 + 1], s[i * 3 + 2]);
  const dist = new Uint8Array(W * H).fill(255);
  let q: number[] = [];
  for (let i = 0; i < W * H; i++) {
    const x = i % W,
      y = (i / W) | 0;
    if (!x || !y || x === W - 1 || y === H - 1) {
      dist[i] = 0;
      q.push(i);
    }
  }
  const near = (i: number) => {
    const x = i % W,
      r: number[] = [];
    if (x) r.push(i - 1);
    if (x < W - 1) r.push(i + 1);
    if (i >= W) r.push(i - W);
    if (i < W * (H - 1)) r.push(i + W);
    return r;
  };
  for (let h = 0; h < q.length; h++)
    for (const j of near(q[h]))
      if (dist[j] && low(j) > 243) {
        dist[j] = 0;
        q.push(j);
      } // paper
  for (let d = 1; d <= 4; d++) {
    const nq: number[] = [];
    for (const i of q)
      for (const j of near(i))
        if (dist[j] === 255) {
          dist[j] = d;
          nq.push(j);
        }
    q = nq;
  }
  for (let i = 0; i < W * H; i++) {
    const d = dist[i];
    let a = d === 0 ? 0 : 1;
    if (d >= 1 && d <= 4) {
      const lowIn = 150 + d * 12;
      a = Math.min(1, Math.max(0, (250 - low(i)) / (250 - lowIn)));
      if (d >= 3) a = Math.max(a, (d - 2) / 2);
    }
    for (let c = 0; c < 3; c++) out[i * 4 + c] = a ? Math.min(255, Math.max(0, (s[i * 3 + c] - (1 - a) * 253) / a)) : 0;
    out[i * 4 + 3] = a * 255;
  }
  await Bun.write('out/tmp/c.rgba', out);
  await $`magick -size ${W}x${H} -depth 8 rgba:out/tmp/c.rgba rig/crawl2/${n}.png`;
}
