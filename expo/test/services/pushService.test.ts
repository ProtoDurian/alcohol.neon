import { describe, expect, test } from 'bun:test';
import type { FirebaseConfig } from '../../src/config/appConfig';
import type { DeviceRepository } from '../../src/data/contracts';
import { dropSettledReminder, type PushPlatform, PushService } from '../../src/services/pushService';

const config = { android: { apiKey: 'made-up', appId: 'app' } } as unknown as FirebaseConfig;

function fake() {
  const made = {
    starts: 0,
    deleted: 0,
    registered: [] as string[],
    events: undefined as Parameters<PushPlatform['start']>[1] | undefined,
    refresh: undefined as ((token: string) => void) | undefined,
  };
  const platform: PushPlatform = {
    start: async (_config, events) => {
      made.starts++;
      made.events = events;
      return true;
    },
    token: async () => 'token-1',
    onToken: listener => {
      made.refresh = listener;
      return () => {
        made.refresh = undefined;
      };
    },
    deleteToken: async () => void made.deleted++,
  };
  const devices = {
    register: async (user: string, token: string, platform: string) => {
      made.registered.push(`${user} ${token} ${platform}`);
      return { ok: true, value: undefined };
    },
  } as unknown as DeviceRepository;
  return { made, platform, devices };
}

describe('PushService', () => {
  test('stays off without the key', async () => {
    const { made, platform, devices } = fake();
    const service = new PushService(platform);
    await service.init(null);
    await service.register('user', devices);
    await service.forget();
    expect([made.starts, made.registered.length, made.deleted]).toEqual([0, 0, 0]);
  });

  test('registers the token and its refreshes, and deletes it on sign-out', async () => {
    const { made, platform, devices } = fake();
    const service = new PushService(platform);
    void service.init(config);
    await service.register('user', devices);
    made.refresh?.('token-2');
    await Promise.resolve();
    expect(made.registered).toEqual(['user token-1 android', 'user token-2 android']);
    await service.forget();
    expect(made.deleted).toBe(1);
    expect(made.refresh).toBeUndefined();
  });

  test('a push reloads, a tapped one opens Today once', async () => {
    const { made, platform } = fake();
    const service = new PushService(platform);
    await service.init(config);
    let arrivals = 0;
    let opens = 0;
    service.arrivals.subscribe(() => arrivals++);
    service.subscribe(() => opens++);
    made.events?.arrived({});
    made.events?.opened();
    expect([arrivals, opens]).toEqual([1, 1]);
    expect(service.takeOpenToday()).toBe(true);
    expect(service.takeOpenToday()).toBe(false);
  });

  test('only a finished Strava push drops a reminder', async () => {
    const dropped: string[] = [];
    const notifications = { cancelDay: async (habit: string, day: string) => void dropped.push(`${habit} ${day}`) };
    await dropSettledReminder({ kind: 'friend_request', habitId: 'h1', localDate: '2026-01-10' }, notifications);
    await dropSettledReminder({ kind: 'strava_done', habitId: 'h1' }, notifications);
    await dropSettledReminder({ kind: 'strava_done', habitId: 'h1', localDate: '2026-01-10' }, notifications);
    expect(dropped).toEqual(['h1 2026-01-10']);
  });
});
