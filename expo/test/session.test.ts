import { expect, test } from 'bun:test';
import { ApiClient } from '../src/api/client';
import { NativeSignInStore } from '../src/auth/nativeStore';
import { Auth, type State } from '../src/auth/session';
import { isValidUsername, usernameProblem } from '../src/auth/usernameRules';
import { SessionCache } from '../src/session/cache';
import { SessionController } from '../src/session/controller';
import { shouldSyncTimezone, TimezonePreference, timezoneSettledMessage } from '../src/session/timezone';

function storage() {
  const data = new Map<string, string>();
  return {
    read: async (key: string) => data.get(key) ?? null,
    write: async (key: string, value: string | null) => {
      if (value === null) data.delete(key);
      else data.set(key, value);
    },
  };
}
const config = { id: 'c1', timezone: 'Asia/Singapore', defaultCharityId: 'ch1' };
const overview = { habits: [], totalSkip: 5, usedSkip: 1 };
test('cache writes merge, expire, and clear across account changes', async () => {
  const cache = new SessionCache(storage());
  await cache.saveConfig('u1', config);
  expect(await cache.load('u1')).toBeNull();
  await Promise.all([cache.saveConfig('u1', config), cache.saveOverview('u1', overview)]);
  const saved = await cache.load('u1');
  expect(saved?.config.id).toBe('c1');
  expect(saved?.overview.usedSkip).toBe(1);
  expect(await cache.load('u2')).toBeNull();
  expect(await cache.load('u1', new Date(Date.now() + 8 * 86400000))).toBeNull();
  await Promise.all([cache.saveOverview('u1', overview), cache.clear()]);
  expect(await cache.load('u1')).toBeNull();
});
test('timezone follows the phone only when it differs and is available', () => {
  const input = { followPhone: true, deviceTimezone: 'Europe/London', configuredTimezone: 'Asia/Singapore' };
  expect(shouldSyncTimezone(input)).toBeTrue();
  expect(shouldSyncTimezone({ ...input, configuredTimezone: null })).toBeTrue();
  expect(shouldSyncTimezone({ ...input, followPhone: false })).toBeFalse();
  expect(shouldSyncTimezone({ ...input, deviceTimezone: null })).toBeFalse();
  expect(shouldSyncTimezone({ ...input, deviceTimezone: '' })).toBeFalse();
  expect(shouldSyncTimezone({ ...input, deviceTimezone: 'Asia/Singapore' })).toBeFalse();
});
test('one sentence per date in order, worst status wins', () => {
  const date = new Date(2026, 0, 6);
  expect(timezoneSettledMessage('Europe/London', [])).toBeNull();
  expect(
    timezoneSettledMessage('America/Los_Angeles', [
      { habitId: 'h1', date: new Date(2026, 0, 7), status: 'vacation' },
      { habitId: 'h1', date, status: 'frozen' },
      { habitId: 'h2', date, status: 'missed' },
    ]),
  ).toBe(
    'Your timezone changed to Los Angeles. Tuesday had already ended there and no freeze was left, so it was missed. Wednesday had already ended there, so your vacation covered it.',
  );
});
test('drafts are account specific, email lasts one hour', async () => {
  const store = new NativeSignInStore(storage());
  const now = new Date(2026, 0, 6);
  await Promise.all([store.saveDraft('apple:1', 'test'), store.saveEmailDraft('test@example.test', now)]);
  expect(await store.draft('apple:1')).toBe('test');
  expect(await store.draft('apple:2')).toBe('');
  expect(await store.emailDraft(now)).toBe('test@example.test');
  expect(await store.emailDraft(new Date(now.getTime() + 3600000))).toBeNull();
  expect(isValidUsername('_aa')).toBeTrue();
  expect(usernameProblem('1a')).toBe('Start with a letter or _.');
});
function fixture(reply?: (path: string, init: RequestInit) => Response | Promise<Response> | undefined) {
  const files = storage();
  const cache = new SessionCache(files);
  const paths: string[] = [];
  const api = new ApiClient(
    'https://example.test',
    async () => 'token',
    undefined,
    async (url, init) => {
      const path = new URL(url).pathname;
      paths.push(path);
      const result = await reply?.(path, init);
      if (result) return result;
      if (path.endsWith('overview')) return Response.json(overview);
      if (path.endsWith('consent')) return Response.json({ hasPaymentConsent: true });
      if (path.endsWith('/Configuration/me')) return Response.json({ principal: config });
      return Response.json({ principal: { active: true, emailVerified: true } });
    },
  );
  const saved = JSON.stringify({
    idToken: `a.${Buffer.from(JSON.stringify({ sub: 'u1' })).toString('base64url')}.b`,
    refresh: 'refresh',
    expires: Date.now() + 60000,
    access: 'token',
    provisioned: true,
  });
  const auth = new Auth(
    {
      request: async () => {
        throw new Error('offline');
      },
      random: async () => '',
      challenge: async () => '',
      browser: async () => null,
    },
    { read: async () => saved, save: async () => {}, clear: async () => {} },
    (_state: State) => {},
    () => {},
  );
  const session = new SessionController(auth, {
    api,
    cache,
    timezonePreference: new TimezonePreference(files),
    timezone: async () => config.timezone,
  });
  return { auth, session, paths, cache };
}
test('cold launch prefetches Today once and waits for the first frame to fetch consent', async () => {
  const gate = Promise.withResolvers<Response>();
  const { auth, session, paths } = fixture(path => (path.endsWith('/Me/All') ? gate.promise : undefined));
  await auth.restore();
  let cleanups = 0;
  session.registerDeviceCleanup(async () => {
    cleanups++;
  });
  const started = session.bootstrap();
  await Bun.sleep(1);
  expect(cleanups).toBe(0);
  expect(paths).toHaveLength(3);
  expect(paths.some(p => p.endsWith('consent'))).toBeFalse();
  gate.resolve(Response.json({ principal: { active: true, emailVerified: true } }));
  await started;
  expect(session.phase).toBe('ready');
  expect(session.hasPaymentConsent).toBeFalse();
  session.markTodayShown();
  session.markTodayShown();
  await Bun.sleep(1);
  expect(paths.filter(p => p.endsWith('consent'))).toHaveLength(1);
  expect(session.hasPaymentConsent).toBeTrue();
  expect((await session.takeOverviewPrefetch())?.ok).toBeTrue();
  expect(session.takeOverviewPrefetch()).toBeNull();
});
test('cached Today is ready before the first reply and survives until refresh', async () => {
  const gate = Promise.withResolvers<Response>();
  const { auth, session, cache, paths } = fixture(path => (path.endsWith('/Me/All') ? gate.promise : undefined));
  await cache.saveConfig('u1', config);
  await cache.saveOverview('u1', overview);
  await auth.restore();
  const run = session.bootstrap();
  await Bun.sleep(1);
  expect(session.phase).toBe('ready');
  expect(session.takeCachedOverview()?.usedSkip).toBe(1);
  expect(session.takeCachedOverview()).toBeNull();
  gate.resolve(new Response(null, { status: 503 }));
  await run;
  expect(session.phase).toBe('error');
  expect(paths.some(p => p.endsWith('overview'))).toBeFalse();
});
for (const status of [409, 500]) {
  test(`configuration creation status ${status}`, async () => {
    let read = 0;
    const { auth, session } = fixture((path, init) => {
      if (path.endsWith('/Configuration/me') && read++ === 0) return new Response(null, { status: 404 });
      if (path.endsWith('/Configuration') && init.method === 'POST') return new Response(null, { status });
    });
    await auth.restore();
    await session.bootstrap();
    expect(session.phase).toBe(status === 409 ? 'ready' : 'error');
    expect(read).toBe(status === 409 ? 2 : 1);
  });
}
test('sign-out waits for outstanding device writes before clearing and drops stale work', async () => {
  const { auth, session } = fixture();
  await auth.restore();
  await session.bootstrap();
  session.start();
  const gate = Promise.withResolvers<void>();
  const order: string[] = [];
  session.registerDeviceCleanup(async () => {
    order.push('clear');
  });
  const generation = session.generation;
  const pending = session.syncDevice(generation, async () => {
    await gate.promise;
    order.push('save');
  });
  await Promise.resolve();
  const logout = auth.signOut();
  expect(session.phase).toBe('idle');
  expect(session.userId).toBeNull();
  gate.resolve();
  await pending;
  await session.syncDevice(generation, async () => {
    order.push('stale');
  });
  await logout;
  expect(order).toEqual(['save', 'clear']);
});
test('timezone sync shares requests, preserves charity and reports settled days once', async () => {
  const { auth, session, paths } = fixture((path, init) => {
    if (path.endsWith('/Configuration/c1')) {
      expect(JSON.parse(String(init.body))).toEqual({ timezone: config.timezone, defaultCharityId: 'ch1' });
      return Response.json({ ...config, settledChecks: [{ habitId: 'h1', date: '06-01-2026', status: 'frozen' }] });
    }
  });
  await auth.restore();
  await session.bootstrap();
  session.config = { ...config, timezone: 'Europe/London' };
  await session.setFollowPhoneTimezone(false);
  expect(await session.syncDeviceTimezone()).toBeFalse();
  await session.setFollowPhoneTimezone(true);
  session.config = { ...config, timezone: 'Europe/London' };
  await Promise.all([session.syncDeviceTimezone(), session.syncDeviceTimezone()]);
  expect(paths.filter(p => p.endsWith('/Configuration/c1'))).toHaveLength(2);
  expect(session.takeTimezoneNotice()).toContain('Tuesday had already ended there');
  expect(session.takeTimezoneNotice()).toBeNull();
});
test('failed timezone update keeps the previous config and ready state', async () => {
  const { auth, session } = fixture(path =>
    path.endsWith('/Configuration/c1') ? new Response(null, { status: 503 }) : undefined,
  );
  await auth.restore();
  await session.bootstrap();
  session.config = { ...config, timezone: 'Europe/London' };
  expect(await session.syncDeviceTimezone()).toBeFalse();
  expect(session.config.timezone).toBe('Europe/London');
  expect(session.phase).toBe('ready');
});
