import { expect, test } from 'bun:test';
import { revealOffset } from '../src/ui/reveal';

const view = { top: 96, bottom: 800 };

test('opening scrolls down until the bottom shows, and no further than the page goes', () => {
  expect(revealOffset(10, view, { top: 300, bottom: 950 }, 'end', 500)).toBe(160);
  expect(revealOffset(10, view, { top: 300, bottom: 950 }, 'end', 100)).toBe(100);
  expect(revealOffset(10, view, { top: 300, bottom: 700 }, 'end', 500)).toBe(10);
});

test('closing scrolls back up until the top shows, and never down', () => {
  expect(revealOffset(160, view, { top: 20, bottom: 72 }, 'start', 500)).toBe(84);
  expect(revealOffset(40, view, { top: -20, bottom: 32 }, 'start', 500)).toBe(0);
  expect(revealOffset(40, view, { top: 300, bottom: 352 }, 'start', 500)).toBe(40);
});
