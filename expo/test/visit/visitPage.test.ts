import { expect, test } from 'bun:test';
import { flightStart, numberScale } from '../../src/features/visit/visitPage';

// Measured in the Flutter app at 412 x 915: the stage is 380 wide and begins at x 16.
const stage = 380;
const one = { width: 64.2, height: 129 };
const fiftyTwo = { width: 152, height: 129 };
const head = stage + 14 - 196 * (1 - 551 / 720);

test('the butterfly takes off behind the head and lands where Flutter lands it', () => {
  const a = flightStart(stage, one, false);
  const b = flightStart(stage, fiftyTwo, false);
  expect(16 + head - a.x).toBeCloseTo(174.8, 0);
  expect(16 + head - b.x).toBeCloseTo(205.1, 0);
  expect(a.y - b.y).toBeCloseTo(651.2 - 647.2, 0);
});

test('the number shrinks to fit the page, and never grows', () => {
  expect(numberScale(one, false)).toBeCloseTo(129 / 141, 3);
  expect(numberScale(fiftyTwo, false)).toBeCloseTo(182 / 228, 3);
  expect(numberScale({ width: 40, height: 40 }, true)).toBe(1);
});
