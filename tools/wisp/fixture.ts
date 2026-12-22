// Writes what the web player computes, for test/puppet_test.dart to match in Flutter. Run by build.sh.
import { Puppet } from '../../packages/puppet/web/puppet.js';
for (const name of ['sitting', 'crawling', 'hanging']) {
  const p: any = new Puppet(await Bun.file(`../../assets/puppets/wisp-${name}.puppet.json`).json()),
    out: any[] = [];
  for (const clip in p.file.clips)
    for (let i = 0; i < 7; i++) {
      const t = +((p.file.clips[clip].duration * i) / 6.3).toFixed(3),
        points: number[][] = [],
        seen = new Set<number>();
      p.update(p.sample(clip, t));
      for (let k = 0; k < p.count; k += 397) {
        const v = p.indices[k];
        if (seen.has(v)) continue;
        seen.add(v);
        points.push([v, ...[0, 1, 2, 3].map(j => +p.vertices[v * 5 + j].toFixed(3))]);
      }
      out.push({ clip, t, count: p.count, points });
    }
  await Bun.write(`../../test/fixtures/puppet/wisp-${name}.expected.json`, JSON.stringify(out));
}
