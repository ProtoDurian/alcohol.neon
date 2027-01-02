import { expect, test } from 'bun:test';
import { AppearanceSetting, isDark } from '../src/theme/appearance';
import { dark, light } from '../src/theme/tokens';

test('system follows the phone, light and dark override it', () => {
  expect(isDark('system', 'dark')).toBe(true);
  expect(isDark('system', 'light')).toBe(false);
  expect(isDark('light', 'dark')).toBe(false);
  expect(isDark('dark', 'light')).toBe(true);
});
test('appearance applies at once and survives a relaunch', async () => {
  let raw: string | null = null;
  const storage = {
    read: async () => raw,
    save: async (value: string) => {
      raw = value;
    },
  };
  const setting = new AppearanceSetting(storage);
  const changes: string[] = [];
  setting.subscribe(() => changes.push(setting.get()));
  const saved = setting.set('light');
  expect(changes).toEqual(['light']);
  await saved;
  const launch = new AppearanceSetting(storage);
  await launch.load();
  expect(launch.get()).toBe('light');
  await launch.set('dark');
  const next = new AppearanceSetting(storage);
  await next.load();
  expect(next.get()).toBe('dark');
});
test('missing or corrupt appearance defaults to system', async () => {
  for (const value of [null, '{not json', '{"themeMode":"other"}']) {
    const setting = new AppearanceSetting({ read: async () => value, save: async () => {} });
    await setting.load();
    expect(setting.get()).toBe('system');
  }
});
test('Sky uses paper ink and the same glass opacity in both themes', () => {
  expect(light.fill).toBe('#fffcf4cf');
  expect(dark.strongFill).toBe('#363647e0');
  expect(light.ink).toBe('#513523');
  expect(dark.onAccent).toBe('#132f45');
});
