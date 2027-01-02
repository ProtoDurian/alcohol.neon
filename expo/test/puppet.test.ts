import { expect, test } from 'bun:test';
import { advance, buffers, type FileData, frameSeconds, load, sample, update } from '../src/puppet';

test('a redraw keeps the last frame time, while resuming from pause starts fresh', () => {
  expect(frameSeconds(1000, 1016)).toBe(0.016);
  expect(frameSeconds(1016, 1033)).toBe(0.017);
  expect(frameSeconds(null, 2000)).toBe(0);
  expect(frameSeconds(2000, 1999)).toBe(0);
});

const poses = {
  sitting: { aspect: 1, clips: ['dream', 'flight', 'wave', 'sway', 'cheer', 'sleepy'] },
  crawling: { aspect: 860 / 540, clips: ['crawl', 'rest', 'nap'] },
  hanging: { aspect: 776 / 484, clips: ['climb', 'swing', 'nap'] },
};
type Fixture = { clip: string; t: number; count: number; points: number[][] };
async function rigFor(pose: string) {
  return load((await Bun.file(`assets/wisp-${pose}.puppet.json`).json()) as FileData);
}
for (const [pose, expected] of Object.entries(poses)) {
  test(pose, async () => {
    const rig = await rigFor(pose);
    const out = buffers(rig);
    const cases: Fixture[] = await Bun.file(`../test/fixtures/puppet/wisp-${pose}.expected.json`).json();
    expect(Object.keys(rig.clips).sort()).toEqual(expected.clips.sort());
    expect(Math.abs(rig.stage.w / rig.stage.h - expected.aspect)).toBeLessThan(1e-6);
    let worst = 0;
    for (const c of cases) {
      sample(rig, out, c.clip, c.t);
      update(rig, out);
      expect(out.count).toBe(c.count);
      for (const [index, x, y, u, v] of c.points) {
        const point = out.vertices[index],
          tex = out.textures[index];
        worst = Math.max(worst, Math.abs(point.x - x), Math.abs(point.y - y), Math.abs(tex.x - u), Math.abs(tex.y - v));
      }
    }
    console.log(pose, cases.length, 'frames, worst error', worst);
    expect(worst).toBeLessThan(0.01);
  });
}

test('swing holds the branch, climb resumes, Reduce Motion holds rest', async () => {
  const rig = await rigFor('hanging');
  const out = buffers(rig);
  advance(rig, out, 'climb', 10, false);
  const along = out.pose.along;
  expect(along).toBeGreaterThan(0.2);
  for (let i = 0; i < 20; i++) {
    advance(rig, out, 'swing', 0.1, false);
    expect(Math.abs(out.pose.along - along)).toBeLessThan(0.01);
  }
  advance(rig, out, 'climb', 0.1, false);
  expect(Math.abs(out.pose.along - along)).toBeLessThan(0.01);
  advance(rig, out, 'climb', 3, false);
  expect(out.pose.along).toBeGreaterThan(along + 0.05);
  advance(rig, out, 'swing', 1, true);
  expect(out.pose).toEqual(rig.rest);
});

test('sitting clips restart and blend undriven controls back to rest', async () => {
  const rig = await rigFor('sitting');
  const out = buffers(rig);
  advance(rig, out, 'cheer', 4.1, false);
  advance(rig, out, 'wave', 0.4, false);
  const fresh = buffers(rig);
  advance(rig, fresh, 'wave', 0.4, false);
  for (const name of rig.names) expect(out.pose[name]).toBeCloseTo(fresh.pose[name], 10);
  advance(rig, out, 'cheer', 0.4, false);
  expect(out.time).toBe(0.4);
});
