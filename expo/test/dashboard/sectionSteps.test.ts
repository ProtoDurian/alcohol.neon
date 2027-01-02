import { expect, test } from 'bun:test';
import { sectionSteps } from '../../src/features/dashboard/todayPlan';

const off = {
  banners: 0,
  visit: false,
  empty: false,
  hint: false,
  first: false,
  later: false,
  expanded: false,
  plan: false,
};

// Flutter's Today counts every section in its list: billing, visit, empty, hint, to do, done, plan hint, nets.
test('an empty Today brings in the visit, the card and the nets one after the other', () => {
  expect(sectionSteps({ ...off, empty: true, visit: true })).toMatchObject({ billing: 0, visit: 1, list: 2, nets: 3 });
  expect(sectionSteps({ ...off, empty: true })).toMatchObject({ list: 1, nets: 2 });
});

test('the nets come right after the sections that are there', () => {
  expect(sectionSteps({ ...off, hint: true, first: true })).toMatchObject({ hint: 1, list: 2, nets: 3 });
  expect(sectionSteps({ ...off, hint: true, first: true, later: true }).nets).toBe(4);
  expect(sectionSteps({ ...off, hint: true, first: true, later: true, expanded: true }).nets).toBe(5);
});

test('with all done the rows share the one card, and a plan hint takes a step', () => {
  expect(sectionSteps({ ...off, later: true, expanded: true })).toMatchObject({ list: 1, nets: 2 });
  expect(sectionSteps({ ...off, later: true, plan: true })).toMatchObject({ plan: 2, nets: 3 });
});

test('a banner moves everything one step', () => {
  expect(sectionSteps({ ...off, banners: 1, first: true })).toMatchObject({ billing: 1, list: 2, nets: 3 });
});
