import { expect, test } from 'bun:test';
import { ApiClient } from '../src/api/client';
import { AppConfig } from '../src/config/appConfig';
import { DevOverrides } from '../src/config/devOverrides';
import { FeatureSwitch } from '../src/config/features';
import { setStorage } from '../src/config/storage';

test('landscape follows the bundle segment and inherits base settings', () => {
  const resolve = AppConfig.resolveForPackage;
  for (const id of ['pichu', 'pikachu', 'raichu', 'lapras'] as const) {
    const config = resolve(`cloud.durian.${id}.alcohol.neon.app`);
    expect(config.landscape).toBe(id);
    expect(config.redirectUri).toContain(id);
    expect(config.scopes).toContain('openid');
    expect(config.socialSignIn).toBe(id === 'pichu');
    expect(config.airwallexEnv).toBe(id === 'pikachu' || id === 'raichu' ? 'production' : 'demo');
  }
  expect(resolve('other').landscape).toBe('pichu');
  expect(resolve('other', undefined, true).landscape).toBe('raichu');
});
test('overrides persist and an empty resource means no resource', async () => {
  let raw: string | null = null;
  setStorage({
    read: async () => raw,
    write: async (_, value) => {
      raw = value;
    },
  });
  await new DevOverrides('pikachu', { zincResource: '' }).save();
  const config = AppConfig.resolveForPackage('other', await DevOverrides.load());
  expect(config.landscape).toBe('pikachu');
  expect(config.apiResources).toEqual([]);
  await DevOverrides.clear();
  expect((await DevOverrides.load()).isEmpty).toBeTrue();
});
test('a failed refresh keeps a saved answer, a missing feature turns it off', async () => {
  let raw: string | null = JSON.stringify({ stakes: true });
  const feature = new FeatureSwitch('stakes', {
    read: async () => raw,
    write: async (_, value) => {
      raw = value;
    },
  });
  let calls = 0;
  feature.subscribe(() => calls++);
  expect(feature.known).toBeFalse();
  await feature.load();
  expect(feature.value).toBeTrue();
  const api = (status: number) =>
    new ApiClient(
      'https://example.test',
      async () => {
        throw new Error('unexpected auth');
      },
      undefined,
      async () => new Response('{}', { status }),
    );
  expect(await feature.refresh(api(503))).toBeNull();
  expect(feature.value).toBeTrue();
  expect(await feature.refresh(api(404))).toBeFalse();
  expect(calls).toBe(2);
  expect(raw).toBe('{"stakes":false}');
});
