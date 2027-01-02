import { expect, test } from 'bun:test';
import { branchLanding, inSight, landingAt } from '../../src/ui/landing';

// Middles measured in the Flutter app at 412 x 915, where the branch area begins at y 90; it draws the butterfly 2
// under its path until it rests.
const measured: [number, number, number][] = [
  [0, 110.9, 177.6],
  [200, 80.6, 189],
  [500, 93.5, 269.2],
  [900, 402.2, 204],
  [1300, 84.3, 86.8],
  [1700, 183, 289.3],
  [2100, 355.3, 174.6],
  [2400, 282.9, 144.2],
];
test('the daily landing flies round the branch where Flutter flies it', () => {
  const { from, to, box } = branchLanding(412);
  for (const [ms, x, y] of measured) {
    const at = landingAt(ms / 2500, from, to, box);
    expect(Math.hypot(at.x - x, at.y + 92 - y)).toBeLessThan(1);
  }
});

test('the landing flies on behind a sheet and waits under a full page', () => {
  expect(inSight(true, '/')).toBe(true);
  expect(inSight(false, '/visit')).toBe(true);
  expect(inSight(false, '/day')).toBe(true);
  expect(inSight(false, '/settings')).toBe(false);
});
