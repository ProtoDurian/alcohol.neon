import { expect, test } from 'bun:test';
import { ago } from '../../src/features/inbox/inboxTime';

test('says how long ago', () => {
  const now = new Date(2026, 0, 10, 12);
  const back = (minutes: number) => ago(new Date(now.getTime() - minutes * 60_000), now);
  expect(back(0)).toBe('Just now');
  expect(back(59)).toBe('59 min ago');
  expect(back(60 * 23)).toBe('23 h ago');
  expect(back(60 * 24 * 6)).toBe('6 d ago');
  expect(back(60 * 24 * 7)).toBe('Sat, Jan 3');
});
