import { expect, mock, test } from 'bun:test';

test('The launch picture goes once, with the first screen that has a size', async () => {
  const said: string[] = [];
  mock.module('expo-splash-screen', () => ({
    preventAutoHideAsync: async () => void said.push('hold'),
    hide: () => void said.push('hide'),
  }));
  const frame = globalThis.requestAnimationFrame;
  globalThis.requestAnimationFrame = done => {
    done(0);
    return 0;
  };
  try {
    const { firstScreen } = await import('../src/startup');
    const laidOut = (width: number, height: number) =>
      firstScreen({ nativeEvent: { layout: { x: 0, y: 0, width, height } } } as never);
    expect(said).toEqual(['hold']);
    laidOut(412, 0);
    expect(said).toEqual(['hold']);
    laidOut(412, 915);
    laidOut(412, 915);
    expect(said).toEqual(['hold', 'hide']);
  } finally {
    globalThis.requestAnimationFrame = frame;
  }
});
