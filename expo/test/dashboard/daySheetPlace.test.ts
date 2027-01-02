import { expect, test } from 'bun:test';
import { butterflyRest, weekFlies } from '../../src/features/dashboard/daySheetPlace';

test("the butterfly rests on today's card, not on the sloth", () => {
  // Flutter, 412 wide, Wednesday not done: 201.5, 271.2 in the sheet (tools/sloth, scene day at 4000 ms).
  const weekTop = 14 + 4 + 84 + 96;
  const row = { x: 6, y: 17 + 29.2 + 9 };
  const wednesday = 3 * (43 + (380 - 6 * 43 - 47) / 6);
  const rest = butterflyRest(weekTop, row, { x: wednesday + 19, y: 18 });
  expect(rest.x).toBeCloseTo(201.5, 1);
  expect(rest.y).toBeCloseTo(271.2, 1);
});

test('the sloth holds still while the butterfly flies, and hears of a change two frames early', () => {
  const rest = 3700;
  expect(weekFlies(0, rest)).toBe(true);
  expect(weekFlies(rest - 50, rest)).toBe(true);
  expect(weekFlies(rest - 33, rest)).toBe(false);
  expect(weekFlies(rest + 5900, rest)).toBe(false);
  expect(weekFlies(rest + 5983, rest)).toBe(true);
  expect(weekFlies(rest + 7250, rest)).toBe(true);
  // The round ends, and begins again at rest.
  expect(weekFlies(rest + 7283, rest)).toBe(false);
  expect(weekFlies(rest, rest)).toBe(false);
});
