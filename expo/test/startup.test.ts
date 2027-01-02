import { afterEach, beforeEach, expect, jest, mock, test } from 'bun:test';

const said: string[] = [];
mock.module('expo-splash-screen', () => ({
  preventAutoHideAsync: async () => void said.push('hold'),
  hide: () => void said.push('hide'),
}));
let launch = 0;
/** Starts the app anew: a module of its own, on a clock of the test's. */
async function start() {
  said.length = 0;
  const { firstScreen, rootMounted } = (await import(
    `../src/startup.ts?launch=${launch++}`
  )) as typeof import('../src/startup');
  expect(said).toEqual(['hold']);
  const laidOut = (width: number, height: number) =>
    firstScreen({ nativeEvent: { layout: { x: 0, y: 0, width, height } } } as never);
  return { rootMounted, laidOut };
}
const frame = globalThis.requestAnimationFrame;
beforeEach(() => {
  jest.useFakeTimers();
  globalThis.requestAnimationFrame = done => {
    done(0);
    return 0;
  };
});
afterEach(() => {
  globalThis.requestAnimationFrame = frame;
  jest.useRealTimers();
});

test('The launch picture goes once, with the first screen that has a size', async () => {
  const { rootMounted, laidOut } = await start();
  rootMounted();
  laidOut(412, 0);
  expect(said).toEqual(['hold']);
  laidOut(412, 915);
  laidOut(412, 915);
  jest.advanceTimersByTime(20_000);
  expect(said).toEqual(['hold', 'hide']);
});

test('The launch picture goes three seconds after the app is mounted, even if no page has a size', async () => {
  const { rootMounted, laidOut } = await start();
  jest.advanceTimersByTime(4000);
  rootMounted();
  laidOut(412, 0);
  jest.advanceTimersByTime(2999);
  expect(said).toEqual(['hold']);
  jest.advanceTimersByTime(1);
  expect(said).toEqual(['hold', 'hide']);
  laidOut(412, 915);
  rootMounted();
  jest.advanceTimersByTime(20_000);
  expect(said).toEqual(['hold', 'hide']);
});

test('The launch picture goes after ten seconds if the app is never mounted', async () => {
  await start();
  jest.advanceTimersByTime(10_000);
  expect(said).toEqual(['hold', 'hide']);
});
