import { expect, test } from 'bun:test';
import { butterflyRest } from '../../src/features/dashboard/daySheetPlace';

test("the butterfly rests on today's card, not on the sloth", () => {
  // Flutter, 412 wide, Wednesday not done: 201.5, 271.2 in the sheet (tools/sloth, scene day at 4000 ms).
  const weekTop = 14 + 4 + 84 + 96;
  const row = { x: 6, y: 17 + 29.2 + 9 };
  const wednesday = 3 * (43 + (380 - 6 * 43 - 47) / 6);
  const rest = butterflyRest(weekTop, row, { x: wednesday + 19, y: 18 });
  expect(rest.x).toBeCloseTo(201.5, 1);
  expect(rest.y).toBeCloseTo(271.2, 1);
});
