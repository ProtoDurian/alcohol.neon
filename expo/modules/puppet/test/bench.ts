// Run with bun --smol from the repository root. Pass a path to a previous
// puppet.ts to replay its math on the same assets and frame schedule.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const expo = resolve(import.meta.dir, '../../..');
const { advance, buffers, load } = await import(resolve(process.argv[2] ?? `${expo}/src/puppet.ts`));
for (const [pose, clip] of [
  ['sitting', 'cheer'],
  ['crawling', 'crawl'],
  ['hanging', 'climb'],
]) {
  const rig = load(JSON.parse(readFileSync(`${expo}/assets/wisp-${pose}.puppet.json`, 'utf8')));
  const out = buffers(rig);
  const samples: number[] = [];
  for (let frame = 0; frame < 2500; frame++) {
    const start = performance.now();
    advance(rig, out, clip, 1 / 60, false);
    if (frame >= 1000) samples.push(performance.now() - start);
  }
  samples.sort((a, b) => a - b);
  console.log(pose, clip, rig.size, 'points', samples[750].toFixed(3), samples[1425].toFixed(3), 'ms median/p95');
}
