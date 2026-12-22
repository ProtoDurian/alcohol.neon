// Do planted limbs move exactly with the ground (or branch)? Do the clips loop, with every control in range?
import { Puppet } from '../../packages/puppet/web/puppet.js';
for (const [file, clip, slide, dist, limbs] of [
  [
    'wisp-crawl',
    'crawl',
    'ground',
    (138 / 0.74) * 4,
    [
      ['fn6', [448.2, 150], -0.32],
      ['hn6', [420.2, 388.6], 0],
      ['ff6', [448.2, 150], -0.82],
      ['hf6', [420.2, 388.6], -0.5],
    ],
  ],
  [
    'wisp-hang',
    'climb',
    'along',
    748,
    [
      ['nearArm', [412, 86], -0.32],
      ['nearLeg', [115, 86], 0],
      ['farArm', [412, 86], -0.82],
      ['farLeg', [115, 86], -0.5],
    ],
  ],
] as any) {
  const f = await Bun.file(`out/${file}.puppet.json`).json(),
    p: any = new Puppet(f),
    D = f.clips[clip].duration;
  console.log(file);
  for (const [n, k, ph] of limbs) {
    let worst = 0,
      last: any = null;
    for (let t = 0; t < D; t += 0.05) {
      const s = p.sample(clip, t);
      p.update(s);
      const m = p.matrices[n],
        q = (s.gait + ph + 2) % 1,
        x = m[0] * k[0] + m[2] * k[1] + m[4] + s[slide] * dist;
      if (q < 0.72 && last && last.q < q) worst = Math.max(worst, Math.abs(x - last.x));
      last = { x, q };
    }
    console.log(' ', n, 'largest slip between frames', worst.toFixed(2));
  }
  for (const c in f.clips) {
    const d = f.clips[c].duration,
      a = p.update(p.sample(c, 0)).vertices.slice(),
      b = p.update(p.sample(c, d - 0.002)).vertices,
      skip = p.parts.filter((q: any) => q.bones[0].startsWith('branch')).map((q: any) => [q.from, q.from + q.n]);
    let g = 0;
    for (let i = 0; i < a.length; i += 5)
      if (a[i + 4] > 0.05 && b[i + 4] > 0.05 && !skip.some(([s, e]: any) => i / 5 >= s && i / 5 < e))
        g = Math.max(g, Math.hypot(a[i] - b[i], a[i + 1] - b[i + 1]));
    const bad = new Set();
    for (let t = 0; t < d; t += 0.03) {
      const s = p.sample(c, t);
      for (const k in s) if (s[k] < f.params[k].min - 0.01 || s[k] > f.params[k].max + 0.01) bad.add(k);
    }
    console.log(' ', c, 'loop gap', g.toFixed(2), 'out of range:', [...bad].join() || 'none');
  }
}
