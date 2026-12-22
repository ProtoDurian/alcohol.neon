// Wisp hanging under a branch, from three paintings made for it. Claws stay hooked where they are; each limb is one bending sheet
// between its claws and the body, so the body can sway and travel below. Units = half a painting pixel. Run after crawl/cut.ts, live/rig.ts
import { $ } from 'bun';
import { params, clips, CYCLES } from './hang-moves.ts';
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
const name = 'wisp-hang',
  W = 1536,
  H = 1024,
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
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) if (d[(y * W + x) * 4 + 3]) d[(y * W + x) * 4 + 3] *= clamp(f(x, y));
  return d;
};
/** Distance inside a polygon, in pixels (negative outside). */
const within = (poly: V[]) => (x: number, y: number) => {
  let ins = false,
    d = 1e9;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [ax, ay] = poly[i],
      [bx, by] = poly[j];
    if (ay > y !== by > y && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) ins = !ins;
    const t = clamp(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2));
    d = Math.min(d, Math.hypot(x - ax - t * (bx - ax), y - ay - t * (by - ay)));
  }
  return ins ? d : -d;
};
// ---------- pieces ----------
const real = (await Bun.file('rig/crawl2/real.json').json())['soft-hang'],
  full = await read('soft-full'),
  PERIOD_PX = 1496;
const armIn = within([
    [765, 120],
    [888, 120],
    [892, 205],
    [882, 240],
    [892, 310],
    [904, 358],
    [920, 408],
    [938, 456],
    [960, 502],
    [994, 555],
    [1028, 605],
    [1048, 660],
    [1050, 780],
    [868, 780],
    [856, 690],
    [828, 620],
    [790, 560],
    [770, 515],
    [757, 470],
    [744, 440],
    [730, 400],
    [730, 340],
    [752, 200],
  ]),
  legIn = within([
    [170, 120],
    [296, 120],
    [292, 205],
    [282, 250],
    [308, 290],
    [350, 325],
    [395, 350],
    [430, 375],
    [460, 410],
    [480, 450],
    [495, 500],
    [505, 560],
    [500, 720],
    [225, 720],
    [222, 520],
    [190, 470],
    [146, 425],
    [120, 320],
    [136, 200],
  ]);
const branch = await (async () => {
  const s = await read('branch-f'),
    d = s.slice();
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const i = (y * W + x) * 4;
      if (x >= PERIOD_PX) d[i + 3] = 0;
      else if (x < 40) for (let c = 0; c < 4; c++) d[i + c] = lerp(s[i + PERIOD_PX * 4 + c], s[i + c], x / 40);
    }
  return d;
})();
const pieces: Record<string, { d: Uint8Array; k: number }> = {
  body: { d: await read('soft-hang'), k: 0.72 },
  branch: { d: branch, k: 0.74 },
  arm: { d: cut(full, (x, y) => (armIn(x, y) / 3) * smooth(735, 600, y + noise(x * 0.12, y * 0.02) * 55)), k: 0.72 },
  leg: {
    d: cut(
      full,
      (x, y) => (legIn(x, y) / 3) * smooth(690, 500, y + noise(x * 0.12, y * 0.02) * 60 + Math.max(0, x - 400) * 0.25),
    ),
    k: 0.72,
  },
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
  if (n === 'branch') {
    x0 = 0;
    x1 = PERIOD_PX - 1;
  }
  const w = x1 - x0 + 1,
    h = y1 - y0 + 1,
    pw = Math.round(w * p.k),
    ph = Math.round(h * p.k);
  await Bun.write('out/tmp/c.rgba', p.d);
  await $`magick -size ${W}x${H} -depth 8 rgba:out/tmp/c.rgba -crop ${w}x${h}+${x0}+${y0} +repage -filter Lanczos -resize ${pw}x${ph}! rig/crawl2/h-${n}.png`;
  cells[n] = { file: `rig/crawl2/h-${n}.png`, x: x0, y: y0, k: p.k, pw, ph, ax: 0, ay: 0 };
}
for (const n of ['wing', 'bug', ...FACE]) cells[n] = { ...seat.cells[n] };
const AW = 1124;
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
const PERIOD = PERIOD_PX / 2,
  CARRY = PERIOD / CYCLES,
  STANCE = 0.74,
  STROKE = CARRY * STANCE,
  BAR = 86;
const bones: any[] = [],
  parts: any[] = [],
  joint = (n: string, parent: string | undefined, at: V, d: any = {}) =>
    bones.push({ name: n, parent, x: at[0], y: at[1], ...d }),
  gait = (f: (g: number) => number) => [1, ['gait', cyc(f)]],
  half = (p: V[]) => i16(p.flatMap(([x, y]) => [x / 2, y / 2])),
  bytes = (w: number[][]) => b64(new Uint8Array(w.flat().map(n => Math.round(clamp(n) * 255))));
joint('sway', undefined, [330, BAR], {
  rot: [[1, ['swing']]],
  ty: [[9, ['sag']], gait(g => 3 * S(g, 2, 0.1))],
  tx: [gait(g => 3 * S(g, 2, 0.35))],
});
joint('rump', 'sway', [180, 290], {
  rot: [gait(g => 1.6 * S(g, 1, 0.1)), [-1.5, ['sag']]],
  sy: [[1], [0.012, ['breath']]],
  ty: [gait(g => 2.5 * S(g, 1, 0.3))],
});
joint('chest', 'sway', [430, 310], {
  rot: [gait(g => 1.6 * S(g, 1, 0.4)), [1.5, ['sag']]],
  sy: [[1], [0.02, ['breath']]],
  ty: [gait(g => 2.5 * S(g, 1, 0.8)), [4, ['sag']]],
});
joint('head', 'chest', [575, 325], {
  rot: [[1, ['head']], gait(g => 1.6 * S(g, 2, 0.6)), [-0.45, ['swing']]],
  tx: [[-3, ['turn']]],
});
/** One limb: claws at (px, 85) on the branch, root held by the body. shift moves the far copy; phase places it in the step. */
function limb(
  n: string,
  cell: string,
  clawX: number,
  home: number,
  phase: number,
  hold: string,
  o: { dx?: number; dy?: number; tint?: number[] } = {},
) {
  const at = (g: number) => {
      const q = (((g + phase) % 1) + 1) % 1,
        st = q < STANCE,
        u = st ? q / STANCE : (q - STANCE) / (1 - STANCE);
      return {
        x: home + (st ? STROKE / 2 - STROKE * u : -STROKE / 2 + STROKE * smooth(0, 1, u)),
        up: st ? 0 : Math.sin(Math.PI * u) ** 1.3,
      };
    },
    dx = o.dx ?? 0,
    dy = o.dy ?? 0;
  joint(n, undefined, [clawX, BAR], {
    rot: [gait(g => -9 * at(g).up)],
    tx: [[-clawX], gait(g => at(g).x)],
    ty: [gait(g => -11 * at(g).up)],
  });
  joint(n + 'Root', hold, [0, 0], { tx: [[dx]], ty: [[dy]] });
  const g = grid(cell, 26),
    mid = (y: number) => (cell === 'arm' ? lerp(822, 945, smooth(300, 680, y)) : lerp(222, 365, smooth(200, 560, y)));
  parts.push({
    name: n,
    vertices: g.p.length,
    xy: half(g.p.map(([x, y]): V => [mid(y) + (x - mid(y)) * lerp(0.95, 0.8, smooth(190, 320, y)), y])),
    uv: u16(g.p.flatMap(q => uv(cell, q))),
    tri: tris(g.t),
    bones: [n, n + 'Root'],
    weights: bytes(
      g.p.map(([, y]) => {
        const t = clamp((y - 205) / 390),
          w = lerp(t, smooth(0, 1, t), 0.35);
        return [1 - w, w];
      }),
    ),
    tint: o.tint,
  });
}
const far = [0.86, 0.78, 0.82],
  quad = tris([0, 1, 2, 1, 3, 2]);
{
  // the branch: one painted length, repeated, sliding past
  const c = cells.branch,
    y0 = c.y / 2 + BAR - 258,
    h = c.ph / c.k / 2;
  joint('branch', undefined, [0, 0], { tx: [[-PERIOD, ['along']]] });
  for (const k of [0, 1, 2])
    parts.push({
      name: 'branch' + k,
      vertices: 4,
      xy: i16([-20, y0, PERIOD - 20, y0, -20, y0 + h, PERIOD - 20, y0 + h]),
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
      bones: ['branch' + ['', 'B', 'C'][k]],
    });
  joint('branchB', undefined, [0, 0], { tx: [[PERIOD], [-PERIOD, ['along']]] });
  joint('branchC', undefined, [0, 0], { tx: [[2 * PERIOD], [-PERIOD, ['along']]] });
}
limb('farLeg', 'leg', 115, 188, -0.5, 'rump', { dx: 52, dy: -6, tint: far });
limb('farArm', 'arm', 412, 478, -0.82, 'chest', { dx: 60, dy: -8, tint: far });
// ---------- body and face ----------
const neck = ([X, Y]: V) => ((X - 950) * 260 - (Y - 470) * 350) / 436,
  hold = (q: V) => {
    const c = smooth(420, 860, q[0]),
      h = smooth(-45, 45, neck(q)) * smooth(930, 985, q[0]);
    return [(1 - c) * (1 - h), c * (1 - h), h];
  };
const F = face({ seat, info: real, cells, joint, i16, u16 }),
  slim = ([x, y]: V): V => {
    const m = 700 + 60 * Math.sin(((x - 225) / 900) * Math.PI),
      f = lerp(0.86, 1, smooth(800, 1000, x));
    return [x, m + (y - m) * f];
  };
{
  const g = grid('body', 24);
  parts.push({
    name: 'body',
    vertices: g.p.length,
    xy: half(g.p.map(slim)),
    uv: u16(g.p.flatMap(q => uv('body', q))),
    tri: tris(g.t),
    bones: ['rump', 'chest', 'head'],
    weights: bytes(g.p.map(hold)),
    morphs: F.morphs(g.p),
  });
}
parts.push(...F.parts());
limb('nearLeg', 'leg', 115, 138, 0, 'rump');
limb('nearArm', 'arm', 412, 414, -0.32, 'chest');
// ---------- butterfly, resting on the belly ----------
const SPOT: V = [318, 284],
  { feet } = old.butterfly;
joint('butterfly', undefined, feet, {
  rot: [
    [1, ['flyTilt']],
    [1, ['swing']],
  ],
  sx: [[0.88]],
  sy: [[0.88]],
  tx: [[1, ['flyX']], [SPOT[0] - feet[0]]],
  ty: [[1, ['flyY']], [SPOT[1] - feet[1]], [-3, ['breath']]],
  follow: [
    { bone: 'rump', point: SPOT, by: [[0.5]] },
    { bone: 'chest', point: SPOT, by: [[0.5]] },
  ],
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
  stage: { x: -14, y: 4, w: 776, h: 484 },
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
  'KB',
);
