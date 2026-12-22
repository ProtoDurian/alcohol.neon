// Crawling Wisp, from three paintings made for it (source/crawl). The step copies film of real three-toed sloths on the ground:
// they crawl on their FOREARMS. The elbow is planted, the forearm lies flat, the body slides past it; the back foot steps up beside
// the elbow. Units = half a painting pixel. Order: bun crawl/cut.ts, bun live/rig.ts (butterfly), bun crawl/rig.ts
import { $ } from 'bun';
import { params, clips, CYCLES } from './moves.ts';
import { face, FACE } from './face.ts';
type V = [number, number];
type Curve = [number, number][];
const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v)),
  lerp = (a: number, b: number, t: number) => a + (b - a) * t,
  smooth = (a: number, b: number, v: number) => {
    const t = clamp((v - a) / (b - a));
    return t * t * (3 - 2 * t);
  };
const b64 = (a: ArrayBufferView) => Buffer.from(a.buffer, a.byteOffset, a.byteLength).toString('base64'),
  i16 = (a: number[]) =>
    b64(
      new Int16Array(
        a.map(v => {
          const r = Math.round(v * 32);
          if (!(Math.abs(r) <= 32767)) throw new Error('out of range ' + v);
          return r;
        }),
      ),
    ),
  u16 = (a: number[]) => b64(new Uint16Array(a.map(v => Math.max(0, Math.round(v * 32))))),
  tris = (a: number[]) => b64(new Uint16Array(a));
const name = 'wisp-crawl',
  W = 1536,
  H = 1024,
  R2D = 180 / Math.PI,
  seat = await Bun.file('out/wisp-live.puppet.json').json(),
  old = await Bun.file('rig/rig.json').json();
const read = async (f: string) => new Uint8Array(await $`magick rig/crawl2/${f}.png -depth 8 rgba:-`.arrayBuffer());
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
const cut = (s: Uint8Array, f: (x: number, y: number) => number) => {
  const d = s.slice();
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) d[(y * W + x) * 4 + 3] *= clamp(f(x, y));
  return d;
};
const inside = (x: number, y: number, cx: number, cy: number, rx: number, ry: number) =>
    ((1 - Math.hypot((x - cx) / rx, (y - cy) / ry)) * Math.min(rx, ry)) / 3,
  fur = (x: number, y: number) => noise(x * 0.02, y * 0.13);
// ---------- pieces ----------
const real = (await Bun.file('rig/crawl2/real.json').json())['soft-crawl'],
  body = await read('soft-crawl'),
  limbs = await read('soft-limbs'),
  top = (x: number, y: number) => (y < 465 ? 1 : 0),
  bot = (x: number, y: number) => 1 - top(x, y);
const pieces: Record<string, { d: Uint8Array; k: number }> = {
  body: { d: body, k: 0.72 },
  arm: {
    d: cut(limbs, (x, y) => top(x, y) * smooth(120, 400, x + fur(x, y) * 60 - Math.abs(y - 250) * 0.35)),
    k: 0.58,
  },
  leg: { d: cut(limbs, (x, y) => bot(x, y) * smooth(130, 430, x + fur(x, y) * 60 - Math.abs(y - 720) * 0.2)), k: 0.52 },
};
type Cell = { file: string; x: number; y: number; k: number; pw: number; ph: number; ax: number; ay: number };
const cells: Record<string, Cell> = {};
for (const [n, p] of Object.entries(pieces)) {
  let x0 = W,
    y0 = H,
    x1 = 0,
    y1 = 0;
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++)
      if (p.d[(y * W + x) * 4 + 3] > 5) {
        x0 = Math.min(x0, x);
        x1 = Math.max(x1, x);
        y0 = Math.min(y0, y);
        y1 = Math.max(y1, y);
      }
  const w = x1 - x0 + 1,
    h = y1 - y0 + 1,
    pw = Math.round(w * p.k),
    ph = Math.round(h * p.k);
  await Bun.write('out/tmp/c.rgba', p.d);
  await $`magick -size ${W}x${H} -depth 8 rgba:out/tmp/c.rgba -crop ${w}x${h}+${x0}+${y0} +repage -filter Lanczos -resize ${pw}x${ph}! rig/crawl2/${n}.png`;
  cells[n] = { file: `rig/crawl2/${n}.png`, x: x0, y: y0, k: p.k, pw, ph, ax: 0, ay: 0 };
}
{
  // soft shadow, and three little tufts of grass in the painting's blues and greens
  const sh = new Uint8Array(160 * 40 * 4);
  for (let y = 0; y < 40; y++)
    for (let x = 0; x < 160; x++)
      sh.set([96, 74, 104, 105 * smooth(1, 0.15, Math.hypot((x - 79.5) / 80, (y - 19.5) / 20))], (y * 160 + x) * 4);
  await Bun.write('out/tmp/c.rgba', sh);
  await $`magick -size 160x40 -depth 8 rgba:out/tmp/c.rgba rig/crawl2/shadow.png`;
  cells.shadow = { file: 'rig/crawl2/shadow.png', x: 0, y: 0, k: 1, pw: 160, ph: 40, ax: 0, ay: 0 };
  const cols = ['#9dbd9f', '#b3cdaa', '#90b3ab', '#c6d6ae'],
    flower = ['', '#f0c4b6', '#a9cbe6'];
  for (let t = 0; t < 3; t++) {
    let s = '';
    const n = 7 + t * 2;
    for (let i = 0; i < n; i++) {
      const x = 40 + (i / (n - 1)) * 60 + hash(i, t) * 6,
        h = 28 + 34 * Math.sin((Math.PI * (i + 0.6)) / n) * (0.6 + hash(t, i) * 0.6),
        lean = (x - 70) * 0.55 + (hash(i, t + 9) - 0.5) * 16;
      s += `<path d="M${x - 4} 92 Q${x + lean * 0.3 - 3} ${92 - h * 0.6} ${x + lean} ${92 - h} Q${x + lean * 0.4 + 4} ${92 - h * 0.5} ${x + 4} 92Z" fill="${cols[(i + t) % 4]}" fill-opacity=".8"/>`;
      if (flower[t] && i % 4 === 2)
        s += `<circle cx="${x + lean}" cy="${92 - h}" r="6" fill="${flower[t]}"/><circle cx="${x + lean}" cy="${92 - h}" r="2.2" fill="#f7dc9a"/>`;
    }
    await Bun.write(`out/tmp/g${t}.svg`, `<svg xmlns="http://www.w3.org/2000/svg" width="140" height="100">${s}</svg>`);
    await $`resvg out/tmp/g${t}.svg out/tmp/g.png`;
    {
      const d = new Uint8Array(await $`magick out/tmp/g.png -blur 0x.7 -depth 8 rgba:-`.arrayBuffer());
      for (let y = 0; y < 100; y++)
        for (let x = 0; x < 140; x++)
          d[(y * 140 + x) * 4 + 3] *= (0.78 + 0.22 * noise(x * 0.16, y * 0.09)) * smooth(93, 74, y);
      await Bun.write('out/tmp/c.rgba', d);
      await $`magick -size 140x100 -depth 8 rgba:out/tmp/c.rgba rig/crawl2/tuft${t}.png`;
    }
    cells['tuft' + t] = { file: `rig/crawl2/tuft${t}.png`, x: 0, y: 0, k: 1, pw: 140, ph: 100, ax: 0, ay: 0 };
  }
}
for (const n of ['wing', 'bug', ...FACE]) cells[n] = { ...seat.cells[n] };
const AW = 1024;
let free = [{ x: 0, y: 0, w: AW, h: 4000 }],
  AH = 0;
for (const c of Object.values(cells).sort((a, b) => b.ph - a.ph)) {
  const w = c.pw + 6,
    h = c.ph + 6,
    f = free.filter(q => q.w >= w && q.h >= h).sort((a, b) => a.y + h - (b.y + h) || a.w - b.w)[0];
  c.ax = f.x + 3;
  c.ay = f.y + 3;
  AH = Math.max(AH, f.y + h);
  free = free.filter(q => q !== f);
  free.push({ x: f.x + w, y: f.y, w: f.w - w, h }, { x: f.x, y: f.y + h, w: f.w, h: f.h - h });
}
AH = Math.ceil(AH / 4) * 4;
await $`magick -size ${AW}x${AH} xc:none ${Object.values(cells).flatMap(c => ['(', c.file, ')', '-geometry', `+${c.ax}+${c.ay}`, '-composite'])} -depth 8 out/${name}.png`;
await $`magick out/${name}.png -quality 80 -define webp:alpha-quality=85 -define webp:method=6 out/${name}.webp`;
const uv = (n: string, [x, y]: V): V => {
  const c = cells[n];
  return [c.ax + clamp((x - c.x) * c.k, 0.5, c.pw - 0.5), c.ay + clamp((y - c.y) * c.k, 0.5, c.ph - 0.5)];
};
const grid = (n: string, step: number) => {
  const c = cells[n],
    d = pieces[n].d,
    w = c.pw / c.k,
    h = c.ph / c.k,
    nx = Math.ceil(w / step),
    ny = Math.ceil(h / step),
    id = new Map<number, number>(),
    p: V[] = [],
    t: number[] = [],
    v = (i: number, j: number) => {
      const k = j * (nx + 1) + i;
      if (!id.has(k)) {
        id.set(k, p.length);
        p.push([c.x + (i / nx) * w, c.y + (j / ny) * h]);
      }
      return id.get(k)!;
    };
  for (let j = 0; j < ny; j++)
    for (let i = 0; i < nx; i++) {
      let any = false;
      for (let y = Math.floor(c.y + (j / ny) * h); y <= c.y + ((j + 1) / ny) * h && !any; y++)
        for (let x = Math.floor(c.x + (i / nx) * w); x <= c.x + ((i + 1) / nx) * w; x++)
          if (x < W && y < H && d[(y * W + x) * 4 + 3] > 5) {
            any = true;
            break;
          }
      if (any) {
        const [a, b, e, f] = [v(i, j), v(i + 1, j), v(i, j + 1), v(i + 1, j + 1)];
        t.push(a, b, e, b, f, e);
      }
    }
  return { p, t };
};

// ---------- the step ----------
const cyc = (f: (g: number) => number, n = 48): Curve =>
    Array.from({ length: n + 1 }, (_, i) => [+(i / n).toFixed(4), +f(i / n).toFixed(3)]),
  S = (g: number, hz: number, ph: number) => Math.sin(2 * Math.PI * (g * hz + ph));
const GROUND = 385,
  STROKE = 138,
  STANCE = 0.74,
  CARRY = STROKE / STANCE; // CARRY = ground covered in one cycle
const PHASE = { hn: 0, fn: -0.32, hf: -0.5, ff: -0.82 }; // back foot, then the front one on the same side, then the other side
const chestX = (g: number) => 5 * S(g, 2, 0.05),
  chestY = (g: number) => 3.5 * S(g, 2, 0.3),
  rumpX = (g: number) => -6 * S(g, 2, -0.02),
  rumpY = (g: number) => -4.5 * S(g, 2, 0.1);
const bones: any[] = [],
  joint = (n: string, parent: string | undefined, at: V, d: any = {}) =>
    bones.push({ name: n, parent, x: at[0], y: at[1], ...d }),
  gait = (f: (g: number) => number) => [1, ['gait', cyc(f)]],
  one = (v: number) => [[v]];
type Limb = {
  cell: string;
  hip: V;
  knee: V;
  tip: V;
  sy: [number, number];
  lo: number;
  mid: number;
  r: number;
  lift: number;
  bend: number;
};
const ARM: Limb = {
    cell: 'arm',
    hip: [250, 250],
    knee: [765, 300],
    tip: [1130, 300],
    sy: [0.74, 0.74],
    lo: 0.66,
    mid: 8,
    r: 30,
    lift: 13,
    bend: 40,
  },
  LEG: Limb = {
    cell: 'leg',
    hip: [330, 700],
    knee: [745, 770],
    tip: [1010, 790],
    sy: [0.66, 0.7],
    lo: 0.6,
    mid: -14,
    r: 38,
    lift: 18,
    bend: 46,
  };
const sheets: Record<string, { L: Limb; at: number[] }> = {};
/** One limb = one painted sheet on a chain of small joints laid along a smooth line: hip, round the elbow or heel, out to the paw. */
function limb(n: keyof typeof PHASE, L: Limb, at: V, hind: boolean, back = 0) {
  const k = hind ? [rumpX, rumpY] : [chestX, chestY],
    g0 = GROUND - back;
  const pose = (g: number) => {
    const q = (((g + PHASE[n]) % 1) + 1) % 1,
      st = q < STANCE,
      u = st ? q / STANCE : (q - STANCE) / (1 - STANCE),
      e = smooth(0, 1, u),
      x = at[0] + L.mid + (st ? STROKE / 2 - STROKE * u : -STROKE / 2 + STROKE * e),
      up = st ? 0 : Math.sin(Math.PI * u) ** 1.3,
      roll = hind ? (st ? smooth(0.7, 1, u) : 1 - smooth(0, 0.4, u)) : 0;
    const el: V = [x, g0 - L.r - L.lift * up - 23 * roll],
      hip: V = [at[0] + k[0](g), at[1] + k[1](g)],
      fo = (hind ? 12 * roll - 6 * up : -9 * up) / R2D;
    return { el, hip, fo };
  };
  const len1 = Math.hypot(L.knee[0] - L.hip[0], L.knee[1] - L.hip[1]) / 2,
    lo = Math.hypot(L.tip[0] - L.knee[0], L.tip[1] - L.knee[1]) / 2,
    flat = (s: number): V =>
      s < 0
        ? [lerp(L.knee[0], L.hip[0], -s) / 2, lerp(L.knee[1], L.hip[1], -s) / 2]
        : [lerp(L.knee[0], L.tip[0], s) / 2, lerp(L.knee[1], L.tip[1], s) / 2];
  // s = -1 at the hip, 0 at the bend, 1 at the paw. The corner is rounded with a quadratic curve.
  const line = (g: number, s: number): V => {
    const { el, hip, fo } = pose(g),
      up = Math.hypot(el[0] - hip[0], el[1] - hip[1]),
      b = Math.min(L.bend, up * 0.8),
      ux = (hip[0] - el[0]) / up,
      uy = (hip[1] - el[1]) / up,
      vx = Math.cos(fo),
      vy = Math.sin(fo),
      reach = lo * L.lo,
      d = s < 0 ? s * up : s * reach;
    if (d <= -b) return [el[0] - ux * d, el[1] - uy * d];
    if (d >= b) return [el[0] + vx * d, el[1] + vy * d];
    const t = (d + b) / (2 * b),
      p = (1 - t) ** 2 * b,
      q = t * t * b;
    return [el[0] + ux * p + vx * q, el[1] + uy * p + vy * q];
  };
  const S0 = [-1, -0.72, -0.46, -0.24, -0.06, 0.14, 0.36, 0.6, 1];
  sheets[n] = { L, at: S0 };
  S0.forEach((s, i) => {
    const c = flat(s),
      e = 0.05,
      dir = (g: number) => {
        const p = line(g, s - e),
          q = line(g, s + e);
        return { a: Math.atan2(q[1] - p[1], q[0] - p[0]) * R2D, l: Math.hypot(q[0] - p[0], q[1] - p[1]) };
      },
      f0 = flat(s - e),
      f1 = flat(s + e),
      rest = Math.atan2(f1[1] - f0[1], f1[0] - f0[0]) * R2D,
      rl = Math.hypot(f1[0] - f0[0], f1[1] - f0[1]);
    joint(n + i, undefined, c, {
      rot: [
        [-rest],
        gait(g => {
          const a = dir(g).a;
          return a < -90 ? a + 360 : a;
        }),
      ],
      sx: [gait(g => Math.max(0.3, dir(g).l / rl))],
      sy: one(lerp(L.sy[0], L.sy[1], (s + 1) / 2)),
      tx: [[-c[0]], gait(g => line(g, s)[0])],
      ty: [[-c[1]], gait(g => line(g, s)[1]), ...(s < -0.1 ? [[10 * -s, ['low']]] : [])],
    });
  });
}
const SH: V = [356, 236],
  HIP: V = [166, 280];
limb('fn', ARM, SH, false);
limb('ff', ARM, [SH[0] + 44, SH[1] + 6], false, 9);
limb('hn', LEG, HIP, true);
limb('hf', LEG, [HIP[0] + 26, HIP[1] + 4], true, 9);
const parts: any[] = [],
  half = (p: V[]) => i16(p.flatMap(([x, y]) => [x / 2, y / 2]));
const sheet = (n: string, tint?: number[]) => {
  const { L, at } = sheets[n],
    g = grid(L.cell, 30),
    s = ([x]: V) =>
      x < L.knee[0] ? -(L.knee[0] - x) / (L.knee[0] - L.hip[0]) : (x - L.knee[0]) / (L.tip[0] - L.knee[0]);
  // the format takes a few bones a part, so each vertex blends the two joints it sits between
  parts.push({
    name: n,
    vertices: g.p.length,
    xy: half(g.p),
    uv: u16(g.p.flatMap(q => uv(L.cell, q))),
    tri: tris(g.t),
    bones: at.map((_, i) => n + i),
    weights: b64(
      new Uint8Array(
        g.p.flatMap(q => {
          const v = s(q),
            w = at.map(() => 0);
          let i = at.findIndex(k => k > v) - 1;
          if (i === -2) w[at.length - 1] = 255;
          else if (i < 0) w[0] = 255;
          else {
            const t = Math.round(smooth(0, 1, (v - at[i]) / (at[i + 1] - at[i])) * 255);
            w[i] = 255 - t;
            w[i + 1] = t;
          }
          return w;
        }),
      ),
    ),
    tint,
  });
};

// ---------- body ----------
const NECK: V = [418, 262];
joint('rump', undefined, [170, 380], {
  rot: [gait(g => 1.1 * S(g, 1, 0.1))],
  tx: [gait(rumpX)],
  ty: [gait(rumpY), [9, ['low']]],
  sx: [[1], [0.006, ['breath']], [0.02, ['low']]],
  sy: [[1], [0.022, ['breath']], [-0.05, ['low']], gait(g => 0.018 * S(g, 2, 0.28))],
});
joint('chest', undefined, [370, 380], {
  rot: [gait(g => 1.3 * S(g, 1, 0.35))],
  tx: [gait(chestX)],
  ty: [gait(chestY), [9, ['low']]],
  sy: [[1], [0.016, ['breath']], [-0.04, ['low']]],
});
joint('head', 'chest', NECK, {
  rot: [[1, ['head']], gait(g => 1.5 * S(g, 2, 0.55) + 1.2 * S(g, 1, 0.2)), [5, ['low']]],
  tx: [[3, ['turn']]],
  ty: [[13, ['low']]],
});
const tuck = ([x, y]: V): V => {
    const off = 1 - smooth(760, 940, x),
      v = y > 520 ? 520 + (y - 520) * lerp(1, 0.76, off) : y;
    return [x, 730 - (730 - v) * lerp(1, 0.8, 1 - smooth(380, 800, x))];
  },
  neck = ([x, y]: V) => ((x - 385) * 107 - (y - 203) * 135) / 172;
const hold = ([X, Y]: V) => {
  const x = X / 2,
    y = Y / 2,
    c = smooth(190, 372, x),
    h = smooth(-28, 46, neck([x, y])) * smooth(360, 410, x);
  return [(1 - c) * (1 - h), c * (1 - h), h];
};
const F = face({ seat, info: real, cells, joint, i16, u16 });
const far = [0.87, 0.79, 0.82],
  quad = tris([0, 1, 2, 1, 3, 2]),
  flatQuad = (n: string, cell: string, x: number, y: number, w: number, h: number, o: any = {}) => {
    const c = cells[cell];
    parts.push({
      name: n,
      vertices: 4,
      xy: i16([x, y, x + w, y, x, y + h, x + w, y + h]),
      uv: u16([
        c.ax + 0.5,
        c.ay + 0.5,
        c.ax + c.pw - 0.5,
        c.ay + 0.5,
        c.ax + 0.5,
        c.ay + c.ph - 0.5,
        c.ax + c.pw - 0.5,
        c.ay + c.ph - 0.5,
      ]),
      tri: quad,
      ...o,
    });
  };
// ground: tufts slide past and come round again, faded at both ends
const PERIOD = CARRY * CYCLES,
  L0 = -110;
function tuft(i: number, kind: number, x: number, y: number, s: number, front: boolean) {
  const p0 = (((x - L0) % PERIOD) + PERIOD) % PERIOD,
    gw = p0 / PERIOD,
    at = (g: number) => L0 + ((((p0 - g * PERIOD) % PERIOD) + PERIOD) % PERIOD),
    e = 1e-4;
  const c: Curve = [
      [0, at(0)],
      [+(gw - e).toFixed(5), L0],
      [+(gw + e).toFixed(5), L0 + PERIOD],
      [1, at(1)],
    ],
    fade = (px: number) => smooth(L0 + 60, L0 + 170, px) * smooth(L0 + PERIOD - 10, L0 + PERIOD - 110, px),
    o: Curve = Array.from({ length: 61 }, (_, k) => [+(k / 60).toFixed(4), +fade(at(k / 60)).toFixed(3)]);
  joint('tuft' + i, undefined, [0, 0], { tx: [[1, ['ground', c]]] });
  flatQuad('tuft' + i, 'tuft' + kind, -70 * s, y - 92 * s, 140 * s, 100 * s, {
    bones: ['tuft' + i],
    opacity: [[front ? 0.95 : 0.7, ['ground', o]]],
  });
}
joint('floor', undefined, [380, GROUND], { tx: [gait(g => (chestX(g) + rumpX(g)) / 2)] });
tuft(0, 1, 40, GROUND - 14, 0.62, false);
tuft(1, 0, 300, GROUND - 16, 0.55, false);
tuft(2, 2, 560, GROUND - 13, 0.6, false);
flatQuad('shadow', 'shadow', 0, GROUND - 26, 720, 44, { bones: ['floor'] });
sheet('hf', far);
sheet('ff', far);
{
  const g = grid('body', 24);
  parts.push({
    name: 'body',
    vertices: g.p.length,
    xy: half(g.p.map(tuck)),
    uv: u16(g.p.flatMap(q => uv('body', q))),
    tri: tris(g.t),
    bones: ['rump', 'chest', 'head'],
    weights: b64(new Uint8Array(g.p.flatMap(q => hold(q).map(n => Math.round(clamp(n) * 255))))),
    morphs: F.morphs(g.p),
  });
}
// ---------- eyelids: a flap of the painted eye patch comes down, with the lash on its edge ----------
parts.push(...F.parts());
sheet('hn');
sheet('fn');
tuft(3, 0, 170, GROUND + 40, 0.8, true);
tuft(4, 1, 470, GROUND + 46, 0.85, true);
tuft(5, 2, 690, GROUND + 38, 0.75, true);
// ---------- butterfly, on top of the head ----------
const TOP: V = [F.perch[0] - 4, F.perch[1] + 5],
  { feet } = old.butterfly;
joint('butterfly', undefined, feet, {
  rot: [[8], [1, ['flyTilt']], [0.6, ['head']]],
  sx: one(0.92),
  sy: one(0.92),
  tx: [[1, ['flyX']], [TOP[0] - feet[0]]],
  ty: [[1, ['flyY']], [TOP[1] - feet[1]]],
  follow: [{ bone: 'head', point: TOP, by: [[1]] }],
});
for (const p of seat.parts)
  if (/^(wing|bug)/.test(p.name)) {
    const c = p.name.startsWith('wing') ? 'wing' : 'bug',
      a = new Uint16Array(new Uint8Array(Buffer.from(p.uv, 'base64')).buffer);
    parts.push({
      ...p,
      uv: u16([...a].map((v, j) => v / 32 + (j & 1 ? cells[c].ay - seat.cells[c].ay : cells[c].ax - seat.cells[c].ax))),
    });
  }
const text = JSON.stringify({
  puppet: 1,
  name,
  image: { file: name + '.webp', w: AW, h: AH },
  stage: { x: -50, y: -60, w: 860, h: 540 },
  params,
  bones,
  parts,
  clips,
});
await Bun.write(`out/${name}.puppet.json`, text);
console.log(
  name,
  '| vertices',
  parts.reduce((n, p) => n + p.vertices, 0),
  '| image',
  AW,
  'x',
  AH,
  (Bun.file(`out/${name}.webp`).size / 1024).toFixed(0),
  'KB | data zipped',
  (Bun.gzipSync(Buffer.from(text), { level: 9 }).length / 1024).toFixed(0),
  'KB | one step carries',
  CARRY.toFixed(0),
);
