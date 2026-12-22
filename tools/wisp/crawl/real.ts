// Brings the painted crawl and hang bodies closer to the original (source/wisp0.webp) without cutting them into pieces: the same
// colours and soft wash patches everywhere, and the original head melted in over a wide, soft neck. Run after crawl/cut.ts.
import { $ } from 'bun';
type V = [number, number];
const W = 1536,
  H = 1024,
  PW = 540,
  PH = 600,
  O = 10;
const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v)),
  lerp = (a: number, b: number, t: number) => a + (b - a) * t,
  smooth = (a: number, b: number, v: number) => {
    const t = clamp((v - a) / (b - a));
    return t * t * (3 - 2 * t);
  };
const hash = (x: number, y: number) => {
    const v = Math.sin(x * 127.1 + y * 311.7) * 43758.5453;
    return v - Math.floor(v);
  },
  noise = (x: number, y: number) => {
    const i = Math.floor(x),
      j = Math.floor(y),
      u = smooth(0, 1, x - i),
      v = smooth(0, 1, y - j);
    return lerp(lerp(hash(i, j), hash(i + 1, j), u), lerp(hash(i, j + 1), hash(i + 1, j + 1), u), v) * 2 - 1;
  };
const strands = (x: number, y: number, a: number) => {
  const c = Math.cos((a * Math.PI) / 180),
    q = Math.sin((a * Math.PI) / 180);
  return noise((y * c - x * q) * 0.2, (x * c + y * q) * 0.03);
};
const old = await Bun.file('rig/rig.json').json(),
  whole = new Uint8Array(
    await $`magick -size ${PW}x${PH} xc:none ${'rig/body.png'} -geometry +${O - 3}+${O - 3} -composite -depth 8 rgba:-`.arrayBuffer(),
  );
const save = async (n: string, d: Uint8Array) => {
  await Bun.write('out/tmp/c.rgba', d);
  await $`magick -size ${W}x${H} -depth 8 rgba:out/tmp/c.rgba rig/crawl2/${n}.png`;
};
const load = async (n: string) => new Uint8Array(await $`magick rig/crawl2/${n}.png -depth 8 rgba:-`.arrayBuffer());
const read = (s: Uint8Array, x: number, y: number) => {
  const X = x + O - 0.5,
    Y = y + O - 0.5,
    i = Math.floor(X),
    j = Math.floor(Y),
    u = X - i,
    v = Y - j,
    w = (t: number) => [
      -0.5 * t ** 3 + t * t - 0.5 * t,
      1.5 * t ** 3 - 2.5 * t * t + 1,
      -1.5 * t ** 3 + 2 * t * t + 0.5 * t,
      0.5 * t ** 3 - 0.5 * t * t,
    ],
    a = w(u),
    b = w(v),
    o = [0, 0, 0, 0];
  for (let n = 0; n < 4; n++)
    for (let m = 0; m < 4; m++) {
      const px = i + m - 1,
        py = j + n - 1;
      if (px < 0 || py < 0 || px >= PW || py >= PH) continue;
      const k = (py * PW + px) * 4,
        q = a[m] * b[n],
        al = s[k + 3] / 255;
      for (let c = 0; c < 3; c++) o[c] += s[k + c] * al * q;
      o[3] += al * q;
    }
  const al = clamp(o[3]);
  return al < 0.004 ? [0, 0, 0, 0] : [clamp(o[0] / al, 0, 255), clamp(o[1] / al, 0, 255), clamp(o[2] / al, 0, 255), al];
};
// ---------- colour: average and spread of the fur, original against new ----------
const stats = (d: Uint8Array, w: number, ok: (x: number, y: number) => boolean) => {
  const s = [0, 0, 0],
    q = [0, 0, 0];
  let n = 0;
  for (let i = 0; i < d.length / 4; i++)
    if (d[i * 4 + 3] > 250 && ok(i % w, (i / w) | 0)) {
      n++;
      for (let c = 0; c < 3; c++) {
        s[c] += d[i * 4 + c];
        q[c] += d[i * 4 + c] ** 2;
      }
    }
  return s.map((v, c) => [v / n, Math.sqrt(q[c] / n - (v / n) ** 2)]);
};
const goal = stats(whole, PW, (_, y) => y > 260);
const grade = (d: Uint8Array, from: number[][], seed: number) => {
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const i = (y * W + x) * 4;
      if (!d[i + 3]) continue;
      const cream = smooth(205, 235, d[i + 2] + 12);
      let col = [0, 1, 2].map(c =>
        lerp(d[i + c], goal[c][0] + (d[i + c] - from[c][0]) * lerp(1, goal[c][1] / from[c][1], 0.6), 0.85),
      );
      const n1 = noise(x * 0.0062 + seed, y * 0.0078) + noise(x * 0.04, y * 0.045 + seed) * 0.16,
        n2 = noise(x * 0.0058 + 40 + seed, y * 0.008 + 7) + noise(x * 0.045 + 9, y * 0.04) * 0.16,
        honey = smooth(0.1, 0.24, n1) * 0.55,
        lilac = smooth(0.2, 0.36, n2) * 0.42;
      col = [col[0] * lerp(1, 1.03, honey), col[1] * lerp(1, 1.02, honey), col[2] * lerp(1, 0.8, honey)];
      col = [col[0] * lerp(1, 0.93, lilac), col[1] * lerp(1, 0.9, lilac), col[2] * lerp(1, 1.08, lilac)];
      for (let c = 0; c < 3; c++) d[i + c] = clamp(lerp(col[c], d[i + c], cream), 0, 255);
    }
  return d;
};
const bodyB = await load('body-b'),
  bodyE = await load('hangbody-e'),
  limbs = await load('limbs-c'),
  full = await load('hang-d'),
  info: any = {};
const sB = stats(bodyB, W, x => x < 760),
  sE = stats(bodyE, W, x => x < 940),
  sL = stats(limbs, W, () => true);
await save('soft-limbs', grade(limbs, sL, 3));
await save('soft-full', grade(full, sE, 11));
// ---------- the original head, melted in ----------
async function dress(
  d: Uint8Array,
  to: string,
  head: { s: number; rot: number; c: V; to: V; melt: V },
  keep: (x: number, y: number) => number,
) {
  const out = new Uint8Array(W * H * 4),
    a = (head.rot * Math.PI) / 180,
    C = Math.cos(a),
    S = Math.sin(a),
    place = ([x, y]: V): V => {
      const dx = (x - head.c[0]) * head.s,
        dy = (y - head.c[1]) * head.s;
      return [head.to[0] + dx * C - dy * S, head.to[1] + dx * S + dy * C];
    };
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const i = (y * W + x) * 4,
        dx = x + 0.5 - head.to[0],
        dy = y + 0.5 - head.to[1],
        px = head.c[0] + (dx * C + dy * S) / head.s,
        py = head.c[1] + (-dx * S + dy * C) / head.s;
      let al = (d[i + 3] / 255) * clamp(keep(x, y)),
        col = [d[i], d[i + 1], d[i + 2]];
      if (px > 60 && px < 372 && py > -6 && py < 300 && !(px > 340 && py > 150)) {
        const t = py + 0.3 * (px - 185) + strands(px, py, 118) * 13,
          h = read(whole, px, py),
          k = h[3] * lerp(1, al, smooth(208, 236, t)) * smooth(head.melt[1], head.melt[0], t);
        if (k > 0.003) {
          const na = k + al * (1 - k);
          col = col.map((q, c) => (h[c] * k + q * al * (1 - k)) / na);
          al = na;
        }
      }
      for (let c = 0; c < 3; c++) out[i + c] = clamp(col[c], 0, 255);
      out[i + 3] = al * 255;
    }
  await save(to, out);
  info[to] = {
    left: old.smile.left,
    right: old.smile.right,
    perch: place(old.butterfly.headPerch),
    rot: head.rot,
    s: head.s,
    to: head.to,
  };
}
const line = (x: number, y: number) => (((x / 2 - 385) * 107 - (y / 2 - 203) * 135) / 172) * 2;
await dress(
  grade(bodyB, sB, 0),
  'soft-crawl',
  { s: 1.87, rot: 0, c: [228, 118], to: [1016, 440], melt: [205, 250] },
  (x, y) =>
    x < 800
      ? 1
      : Math.min(
          (18 - line(x, y) + strands(x, y, 60) * 10) / 8,
          (1 - Math.hypot((x - 800) / 272, (y - 548) / 232) + strands(x, y, -35) * 0.03) * 45,
        ),
);
await dress(
  grade(bodyE, sE, 11),
  'soft-hang',
  { s: 1.87, rot: 27, c: [228, 118], to: [1180, 500], melt: [205, 250] },
  (x, y) => (x < 900 ? 1 : (1 - Math.hypot((x - 900) / 262, (y - 640) / 262) + strands(x, y, -35) * 0.035) * 45),
);
await Bun.write('rig/crawl2/real.json', JSON.stringify(info));
