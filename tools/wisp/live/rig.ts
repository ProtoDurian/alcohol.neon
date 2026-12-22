// Brings the original painting to life. The whole of Wisp is ONE sheet of real paint, bent smoothly; nothing is cut or redrawn
// except what must move on its own: eyes, open mouth, butterfly. Units = pixels of source/wisp0.webp. bun live/rig.ts
import { $ } from 'bun';
import { params, clips } from './moves.ts';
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
          if (Math.abs(r) > 32767) throw new Error('out of range ' + v);
          return r;
        }),
      ),
    ),
  u16 = (a: number[]) => b64(new Uint16Array(a.map(v => Math.max(0, Math.round(v * 32))))),
  tris = (a: number[]) => b64(new Uint16Array(a));
const curve = (f: (x: number) => number, a: number, b: number, n = 12): Curve =>
  Array.from({ length: n + 1 }, (_, i) => {
    const x = lerp(a, b, i / n);
    return [+x.toFixed(3), +f(x).toFixed(4)];
  });
const line = (k: V[], x: number) => {
  if (x <= k[0][0]) return k[0][1];
  for (let i = 1; i < k.length; i++)
    if (x <= k[i][0]) return lerp(k[i - 1][1], k[i][1], (x - k[i - 1][0]) / (k[i][0] - k[i - 1][0]));
  return k[k.length - 1][1];
};
const old = await Bun.file('rig/rig.json').json(),
  name = 'wisp-live',
  Q = 2;
await $`mkdir -p rig/live out/tmp`;

// ---------- one image ----------
type Cell = {
  file: string;
  x: number;
  y: number;
  w: number;
  h: number;
  k: number;
  pw: number;
  ph: number;
  ax: number;
  ay: number;
};
const cells: Record<string, Cell> = {};
for (const [n, src, k] of [
  ['body', 'body', Q],
  ['white', 'eyewhite', 2],
  ['iris', 'iris', 2],
  ['wing', 'wing', 2],
  ['bug', 'butterfly-body', 2],
] as [string, string, number][]) {
  const l = old.layers[src] ?? { file: 'body.png', x: -Number(process.env.BX ?? 3), y: -Number(process.env.BY ?? 3) },
    [w, h] = (await $`magick identify -format "%w %h" rig/${l.file}`.text()).split(' ').map(Number),
    pw = Math.round(w * k),
    ph = Math.round(h * k);
  await $`magick rig/${l.file} -filter Lanczos -resize ${pw}x${ph}! -unsharp 0x1.1+0.35+0.01 rig/live/${n}.png`;
  cells[n] = { file: `rig/live/${n}.png`, x: l.x, y: l.y, w, h, k, pw, ph, ax: 0, ay: 0 };
}
const flatCell = async (n: string, w: number, h: number, f: (x: number, y: number) => number[]) => {
  const d = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) d.set(f(x + 0.5, y + 0.5), (y * w + x) * 4);
  await Bun.write('out/tmp/c.rgba', d);
  await $`magick -size ${w}x${h} -depth 8 rgba:out/tmp/c.rgba rig/live/${n}.png`;
  cells[n] = { file: `rig/live/${n}.png`, x: 0, y: 0, w, h, k: 1, pw: w, ph: h, ax: 0, ay: 0 };
};
await flatCell('ink', 16, 24, (_, y) => [58, 30, 30, 255 * smooth(1, 0.6, Math.abs(y - 12) / 9)]);
await flatCell('mouth', 64, 40, (x, y) => {
  const t = smooth(1.05, 0.8, Math.hypot((x - 32) / 24, (y - 42) / 22));
  return [lerp(176, 226, t), lerp(104, 150, t), lerp(88, 130, t), 255];
});
const AW = 1360;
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
await $`magick out/${name}.png -quality 78 -define webp:alpha-quality=85 -define webp:method=6 out/${name}.webp`;
const uv = (n: string, [x, y]: V): V => {
  const c = cells[n];
  return [c.ax + clamp((x - c.x) * c.k, 0.5, c.pw - 0.5), c.ay + clamp((y - c.y) * c.k, 0.5, c.ph - 0.5)];
};

// ---------- how strongly each joint holds each point of the painting ----------
const BONES = ['root', 'chest', 'head', 'upper', 'fore', 'hand', 'kneeL', 'kneeR', 'foot'],
  NECK: V = [188, 236],
  SHOULDER: V = [256, 238],
  ELBOW: V = [326, 366],
  WRIST: V = [436, 174];
const torsoEdge: V[] = [
    [205, 249],
    [260, 252],
    [330, 264],
    [380, 285],
    [435, 305],
  ],
  thighTop: V[] = [
    [290, 440],
    [305, 432],
    [325, 422],
    [340, 413],
    [367, 397],
    [400, 387],
    [430, 378],
    [500, 380],
  ],
  gap: V[] = [
    [335, 257],
    [362, 265],
    [380, 274],
    [409, 290],
    [440, 308],
  ];
/** Which side of the gap a bit of paint is on: the raised arm, or the body and legs behind it. */
const armSide = ([x, y]: V) =>
  (x > 372 && y < 300) || (y > 200 && y < line(thighTop, x) && x > (y > 335 ? line(gap, y) : line(torsoEdge, y)));
function hold([x, y]: V, arm: boolean): number[] {
  const inArm =
    x > 372 && y < 300
      ? 1
      : y > 335
        ? lerp(smooth(-10, 26, x - 264), arm ? 1 : 0, smooth(335, 385, y))
        : y > 200
          ? smooth(-10, 8 + 18 * smooth(260, 330, y), x - line(torsoEdge, y))
          : 0;
  const s = (x - 255) * 0.41 + (y - 235) * 0.91,
    sd = ((x - 316) * 95 - (y - 313) * 21) / 97.3,
    f = inArm * smooth(-24, 28, sd),
    up = inArm * Math.max(f, smooth(8, 92, s)),
    h = f * smooth(-30, 16, (x - 436) * 0.95 - (y - 174) * 0.3);
  const c = inArm > 0 ? lerp(smooth(478, 330, y), 1, up) : smooth(478, 330, y),
    t = y + 0.3 * (x - 185),
    hd = inArm > 0.5 ? 0 : smooth(292, 190, t);
  const kl = smooth(105, 20, Math.hypot(x - 55, (y - 480) * 1.05)),
    kr = smooth(115, 25, Math.hypot(x - 455, (y - 465) * 1.05)) * (inArm ? 0 : 1),
    ft = smooth(40, 8, Math.hypot(x - 178, y - 556)) * smooth(520, 535, y);
  const body = [1 - c, c * (1 - hd) * (1 - up), c * hd, up * (1 - f) * c, (f - h) * c, h * c],
    legs = body[0];
  return [
    legs * (1 - kl) * (1 - kr) * (1 - ft),
    ...body.slice(1),
    legs * kl,
    legs * kr,
    legs * ft * (1 - kl) * (1 - kr),
  ];
}
// ---------- small head turns: the face is a rounded form, so its middle slides further than its edges ----------
const E1: V = [Math.cos(0.47), -Math.sin(0.47)],
  E2: V = [Math.sin(0.47), Math.cos(0.47)],
  along = ([x, y]: V): V => {
    const dx = x - 262,
      dy = y - 112;
    return [dx * E1[0] + dy * E1[1], dx * E2[0] + dy * E2[1]];
  };
const deep = (p: V) => {
  const [u, v] = along(p),
    r = Math.hypot(u / 118, v / 108),
    n = along([296, 104]);
  return 74 * Math.max(0, 1 - r * r) + 20 * Math.exp(-((u - n[0]) ** 2 + (v - n[1]) ** 2) / 900);
};
const turned = (p: V[]) => {
  const z = p.map(q => deep(q));
  return [
    { by: [[1, ['turn']]], xy: i16(z.flatMap(d => [d * 0.3 * E1[0], d * 0.3 * E1[1]])) },
    { by: [[1, ['nod']]], xy: i16(z.flatMap(d => [d * 0.2 * E2[0], d * 0.2 * E2[1]])) },
  ];
};

const parts: any[] = [];
const grinOf = (ps: V[]) =>
  ps.flatMap(q => {
    const g = (c: V, x: number, y: number) => {
        const e = Math.exp(-((q[0] - c[0]) ** 2 + (q[1] - c[1]) ** 2) / 200);
        return [x * e, y * e];
      },
      l = g(old.smile.left, -3, -3.6),
      r = g(old.smile.right, 1.8, -4);
    return [l[0] + r[0], l[1] + r[1]];
  });
{
  // the painting
  const c = cells.body,
    raw = new Uint8Array(await $`magick rig/body.png -depth 8 rgba:-`.arrayBuffer()),
    step = 9,
    nx = Math.ceil(c.w / step),
    ny = Math.ceil(c.h / step),
    id = new Map<number, number>(),
    p: V[] = [],
    cellsOf: { t: number[]; o: number }[] = [];
  const arms: boolean[] = [],
    v = (i: number, j: number, arm: boolean) => {
      const y = (j / ny) * c.h,
        k = (j * (nx + 1) + i) * 2 + (arm && y > 335 ? 1 : 0);
      if (!id.has(k)) {
        id.set(k, p.length);
        arms.push(arm);
        p.push([c.x + (i / nx) * c.w, c.y + (j / ny) * c.h]);
      }
      return id.get(k)!;
    };
  for (let j = 0; j < ny; j++)
    for (let i = 0; i < nx; i++) {
      let any = 0,
        sx = 0,
        sy = 0;
      for (let y = Math.floor((j / ny) * c.h); y < Math.min(c.h, ((j + 1) / ny) * c.h + 1); y++)
        for (let x = Math.floor((i / nx) * c.w); x < Math.min(c.w, ((i + 1) / nx) * c.w + 1); x++)
          if (raw[(y * c.w + x) * 4 + 3] > 4) {
            any++;
            sx += x;
            sy += y;
          }
      if (any) {
        const arm = armSide([c.x + sx / any, c.y + sy / any]),
          q = [v(i, j, arm), v(i + 1, j, arm), v(i, j + 1, arm), v(i + 1, j + 1, arm)];
        cellsOf.push({ t: [q[0], q[1], q[2], q[1], q[3], q[2]], o: 0 });
      }
    }
  const w = p.map((q, i) => hold(q, arms[i]));
  for (const q of cellsOf) q.o = Math.max(...q.t.map(i => w[i][3] + w[i][4] + w[i][5]));
  cellsOf.sort((a, b) => a.o - b.o); // arm on top
  parts.push({
    name: 'painting',
    vertices: p.length,
    xy: i16(p.flat()),
    uv: u16(p.flatMap(q => uv('body', q))),
    tri: tris(cellsOf.flatMap(q => q.t)),
    bones: BONES,
    weights: b64(
      new Uint8Array(
        w.flatMap(q => {
          const r = q.map(n => Math.round(clamp(n) * 255));
          if (!r.some(Boolean)) r[0] = 255;
          return r;
        }),
      ),
    ),
    morphs: [...turned(p), { by: [[1, ['smile']]], xy: i16(grinOf(p)) }],
  });
}
const ladder = (n: number) => {
    const q: number[] = [];
    for (let i = 0; i < n; i++) {
      const a = i * 2;
      q.push(a, a + 1, a + 2, a + 1, a + 3, a + 2);
    }
    return tris(q);
  },
  less = (a: V[], b: V[]) => a.flatMap((q, i) => [q[0] - b[i][0], q[1] - b[i][1]]);
{
  // open mouth, under the painted smile
  const A: V = [274.5, 121.5],
    B: V = [317, 100],
    C: V = [291.5, 142.5],
    n = 12,
    at = (t: number): V => [0, 1].map(j => (1 - t) ** 2 * A[j] + 2 * t * (1 - t) * C[j] + t * t * B[j]) as V,
    ts = Array.from({ length: n + 1 }, (_, i) => i / n),
    p = ts.flatMap(t => [at(t), at(t)]),
    c = cells.mouth;
  parts.push({
    name: 'mouth',
    vertices: p.length,
    xy: i16(p.flat()),
    uv: u16(ts.flatMap(t => [c.ax + 6 + 52 * t, c.ay + 2, c.ax + 6 + 52 * t, c.ay + 37])),
    tri: ladder(n),
    bones: ['head'],
    morphs: [
      ...turned(p),
      { by: [[1, ['smile']]], xy: i16(grinOf(p)) },
      {
        by: [[1, ['mouth']]],
        xy: i16(
          ts.flatMap(t => {
            const d = 8 * Math.sin(Math.PI * t) ** 0.8;
            return [0, 0, E2[0] * d, E2[1] * d];
          }),
        ),
      },
    ],
    opacity: [
      [
        1,
        [
          'mouth',
          [
            [0.03, 0],
            [0.12, 1],
          ],
        ],
      ],
    ],
  });
}
for (const e of old.eyes) {
  // the painted eyes, with lids that close
  const n = e.upper.length - 1,
    O: V = e.upper[0],
    I: V = e.upper[n],
    L = Math.hypot(I[0] - O[0], I[1] - O[1]),
    ex: V = [(I[0] - O[0]) / L, (I[1] - O[1]) / L],
    nr: V = [-ex[1], ex[0]],
    bowed = (i: number, d: number): V => {
      const k = i / n,
        b = d * 4 * k * (1 - k);
      return [lerp(O[0], I[0], k) + nr[0] * b, lerp(O[1], I[1], k) + nr[1] * b];
    },
    D = e.closedDepth,
    J = -D * 2.1;
  const open = Array.from({ length: n + 1 }, (_, i) => [e.upper[i], e.lower[i]] as V[]).flat(),
    shut = Array.from({ length: n + 1 }, (_, i) => [bowed(i, D), bowed(i, D)]).flat() as V[],
    happy = Array.from({ length: n + 1 }, (_, i) => {
      const q = bowed(i, D + J),
        r = bowed(i, D);
      return [
        [q[0] - r[0], q[1] - r[1]],
        [q[0] - r[0], q[1] - r[1]],
      ];
    }).flat(2);
  const lids = (p0: V[], p1: V[], up: number[], k = 0) => [
      ...turned(p0),
      { by: [[1, ['blink']]], xy: i16(less(p1, p0)), uv: k ? i16(less(p1, p0).map(d => d * k)) : undefined },
      { by: [[1, ['blink'], ['joy']]], xy: i16(up), uv: undefined },
    ],
    gone = [
      [
        1,
        [
          'blink',
          [
            [0.93, 1],
            [0.985, 0],
          ],
        ],
      ],
    ];
  for (const l of ['white', 'iris']) {
    const k = cells[l].k,
      ir = l === 'iris';
    parts.push({
      name: l + e.name,
      vertices: open.length,
      xy: i16(open.flat()),
      uv: u16(open.flatMap(q => uv(l, q))),
      tri: ladder(n),
      bones: ['head'],
      morphs: [
        ...lids(open, shut, happy, k),
        ...(ir
          ? [
              { by: [[1, ['gazeX']]], uv: i16(open.flatMap(() => [-k * ex[0], -k * ex[1]])) },
              { by: [[1, ['gazeY']]], uv: i16(open.flatMap(() => [-k * nr[0], -k * nr[1]])) },
            ]
          : []),
      ],
      opacity: gone,
    });
  }
  const stroke = (q: V[]) =>
      q.flatMap((c, i) => {
        const a = q[Math.max(0, i - 1)],
          b = q[Math.min(n, i + 1)],
          m = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1,
          w = e.lash * (0.5 + 0.75 * Math.sin(Math.PI * clamp((i / n) * 0.8 + 0.12))) * 1.3;
        return [-1, 1].map((s): V => [c[0] - ((b[1] - a[1]) / m) * s * w, c[1] + ((b[0] - a[0]) / m) * s * w]);
      }),
    l0 = stroke(e.upper),
    l1 = stroke(Array.from({ length: n + 1 }, (_, i) => bowed(i, D))),
    k = cells.ink;
  parts.push({
    name: 'lash' + e.name,
    vertices: l0.length,
    xy: i16(l0.flat()),
    uv: u16(l0.flatMap((_, i) => [k.ax + 8, k.ay + 12 + (i % 2 ? 9 : -9)])),
    tri: ladder(n),
    bones: ['head'],
    morphs: lids(l0, l1, happy),
  });
}
// ---------- butterfly ----------
const { feet, hinge, axis: ax, headPerch } = old.butterfly,
  nl: V = [ax[1], -ax[0]],
  box = (n: string) => {
    const c = cells[n];
    return (
      [
        [0, 0],
        [1, 0],
        [0, 1],
        [1, 1],
      ] as V[]
    ).map(([u, v]): V => [c.x + u * c.w, c.y + v * c.h]);
  },
  quad = tris([0, 1, 2, 1, 3, 2]),
  rad = Math.PI / 180;
const wing = (n: string, k: number, tint?: number[]) => {
  const q = box('wing'),
    d = q.map(p => [
      (p[0] - hinge[0]) * ax[0] + (p[1] - hinge[1]) * ax[1],
      (p[0] - hinge[0]) * nl[0] + (p[1] - hinge[1]) * nl[1],
    ]);
  return {
    name: n,
    vertices: 4,
    xy: i16(d.flatMap(([a]) => [hinge[0] + a * ax[0], hinge[1] + a * ax[1]])),
    uv: u16(q.flatMap(p => uv('wing', p))),
    tri: quad,
    bones: ['butterfly'],
    tint,
    morphs: [
      {
        by: [[1, ['wing', curve(v => Math.cos(v * rad), 0, 80, 16)]]],
        xy: i16(d.flatMap(([, b]) => [b * nl[0], b * nl[1]])),
      },
      {
        by: [[1, ['wing', curve(v => Math.sin(v * rad), 0, 80, 16)]]],
        xy: i16(d.flatMap(([, b]) => [b * ax[0] * k, b * ax[1] * k])),
      },
    ],
  };
};
parts.push(
  wing('wingFar', -0.42, [0.74, 0.78, 0.88]),
  {
    name: 'bug',
    vertices: 4,
    xy: i16(box('bug').flat()),
    uv: u16(box('bug').flatMap(p => uv('bug', p))),
    tri: quad,
    bones: ['butterfly'],
  },
  wing('wingNear', 0.42),
);

// ---------- joints ----------
const bones: any[] = [],
  joint = (n: string, parent: string | undefined, at: V, d: any = {}) =>
    bones.push({ name: n, parent, x: at[0], y: at[1], ...d }),
  flat = curve(v => (Math.abs(v) < 0.12 ? (v < 0 ? -0.12 : 0.12) : v), -1, 1, 40);
joint('root', undefined, [250, 560], {
  rot: [[1, ['tip']]],
  sx: [
    [1, ['face', flat]],
    [-0.8, ['face', flat], ['squash']],
  ],
  sy: [[1], [1, ['squash']]],
  ty: [[-1, ['hop']]],
});
joint('chest', 'root', [215, 470], {
  rot: [[1, ['lean']]],
  sx: [[1], [0.01, ['breath']]],
  sy: [[1], [0.014, ['breath']], [0.05, ['stretch']]],
  tx: [[1, ['sway']]],
});
joint('head', 'chest', NECK, {
  rot: [
    [1, ['head']],
    [-0.35, ['lean']],
  ],
  tx: [[4, ['turn']]],
  ty: [[3, ['nod']]],
});
joint('upper', 'chest', SHOULDER, { rot: [[-1, ['arm']]] });
joint('fore', 'upper', ELBOW, { rot: [[-1, ['elbow']]] });
joint('hand', 'fore', WRIST, { rot: [[-1, ['hand']]] });
joint('kneeL', 'root', [150, 545], { rot: [[1, ['kneeL']]] });
joint('kneeR', 'root', [350, 545], { rot: [[-1, ['kneeR']]] });
joint('foot', 'root', [205, 548], { rot: [[1, ['foot']]] });
joint('crown', 'head', headPerch, { tx: [[7, ['turn']]], ty: [[6], [5, ['nod']]] });
const off: any = [
    'onHand',
    [
      [0, 1],
      [1, 0],
    ],
  ],
  sgn: any = [
    'flyTurn',
    [
      [-0.001, -1],
      [0, 1],
    ],
  ];
joint('butterfly', undefined, feet, {
  rot: [
    [1, ['flyTilt'], sgn],
    [0.6, ['head'], ['onHead'], off],
  ],
  sx: [[1, ['flyTurn', flat]]],
  tx: [
    [1, ['flyX']],
    [headPerch[0] - feet[0], off],
  ],
  ty: [
    [1, ['flyY']],
    [headPerch[1] - feet[1], off],
  ],
  follow: [
    { bone: 'hand', point: feet, by: [[1, ['onHand']]] },
    { bone: 'crown', point: headPerch, by: [[1, ['onHead'], off]] },
  ],
});

const text = JSON.stringify({
  puppet: 1,
  name,
  cells,
  image: { file: name + '.webp', w: AW, h: AH },
  stage: { x: -85, y: -135, w: 720, h: 720 },
  params,
  bones,
  parts,
  clips,
});
await Bun.write(`out/${name}.puppet.json`, text);
console.log(
  name,
  '| vertices',
  parts.reduce((n, p) => n + (p.vertices ?? 0), 0),
  '| image',
  AW,
  'x',
  AH,
  (Bun.file(`out/${name}.webp`).size / 1024).toFixed(0),
  'KB | data zipped',
  (Bun.gzipSync(Buffer.from(text), { level: 9 }).length / 1024).toFixed(0),
  'KB',
);
