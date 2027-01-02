import { beforeEach, expect, test } from 'bun:test';
import { setStorage } from '../../src/config/storage';
import { rowHint } from '../../src/features/dashboard/rowHint';

let saved: string | null = null;
let answer = () => {};
beforeEach(() => {
  setStorage({
    read: () =>
      new Promise(resolve => {
        answer = () => resolve(saved);
      }),
    write: async (_key, value) => {
      saved = value;
    },
  });
});
test('the swipe line stays away until the phone has said, and for good once sent away', async () => {
  const first = rowHint.load();
  expect(rowHint.get()).toBe(false);
  answer();
  await first;
  expect(rowHint.get()).toBe(true);
  await rowHint.dismiss();
  expect(rowHint.get()).toBe(false);
  const next = rowHint.load();
  expect(rowHint.get()).toBe(false);
  answer();
  await next;
  expect(rowHint.get()).toBe(false);
});
