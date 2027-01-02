import { expect, test } from 'bun:test';
import { flightAt, wingBeats } from '../../src/features/visit/flight';

test('from the count, down to the middle, then over the top', () => {
  const from = { x: 150, y: 140 };
  expect(flightAt(0, from, 376)).toMatchObject({ ...from, width: 36 });
  expect(flightAt(700, from, 376)).toMatchObject({ x: 186, y: 272 });
  expect(flightAt(1300, from, 376)).toMatchObject({ y: -230, width: 430 });
  expect(flightAt(700, from, 752)).toMatchObject({ x: 372, y: 272 });
  expect(wingBeats).toEqual([275, 505, 735, 965, 1195]);
});
