import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import type { HabitOverviewHabitRes } from '../../src/api/zinc';
import { StakesFeature } from '../../src/config/features';
import { NotificationService, type Reminder, type ReminderPlatform } from '../../src/services/notificationService';
import { lastCallLines, moneyLines, zeroLines } from '../../src/services/reminderPlan';

function habit({
  id,
  timezone = 'America/New_York',
  time = '09:00:00',
  day = 0,
  enabled = true,
}: {
  id?: string;
  timezone?: string | null;
  time?: string | null;
  day?: number;
  enabled?: boolean;
} = {}) {
  return {
    id,
    name: 'Read',
    timezone,
    notificationTime: time,
    days: Array.from({ length: 7 }, (_, i) => i === day),
    enabled,
    stake: { amount: 1 },
    charity: {},
    status: { currentStreak: 0, maxStreak: 0, isCompleteToday: false, week: {} },
    timeLeftToEodMinutes: 0,
    version: { version: 1, isActive: true },
  } as unknown as HabitOverviewHabitRes;
}

function fake() {
  const scheduled: Reminder[] = [];
  const cancelled: string[] = [];
  let asked = 0;
  const platform: ReminderPlatform = {
    requestPermission: async () => {
      asked++;
      return true;
    },
    schedule: async r => void scheduled.push(r),
    pending: async () => scheduled,
    cancel: async id => void cancelled.push(id),
    cancelAll: async () => void scheduled.splice(0),
  };
  return { platform, scheduled, cancelled, asked: () => asked };
}

async function syncAt(now: string, habits: HabitOverviewHabitRes[]) {
  const phone = fake();
  await new NotificationService({ now: () => new Date(now), platform: phone.platform }).syncHabits(habits);
  return phone;
}
// The habits' own reminders, without the 9pm last calls.
const own = (all: Reminder[]) => all.filter(r => !lastCallLines.includes(r.body));

describe('NotificationService', () => {
  // As in the Flutter tests: money stakes on.
  beforeAll(() => StakesFeature.answer(true));
  afterAll(() => StakesFeature.answer(false));

  test('each habit uses its own zone and calendar date', async () => {
    const { scheduled } = await syncAt('2026-01-04T01:00:00Z', [
      habit({ day: 6 }),
      habit({ timezone: 'Asia/Singapore' }),
    ]);
    expect(own(scheduled).map(r => r.at?.toISOString())).toEqual([
      '2026-01-10T14:00:00.000Z',
      '2026-01-11T01:00:00.000Z',
    ]);
    expect(own(scheduled)[0].title).toBe('Read. You in?');
    expect([...moneyLines, ...zeroLines]).toContain(own(scheduled)[0].body);
    expect(scheduled.filter(r => lastCallLines.includes(r.body)).map(r => r.at?.toISOString())).toEqual([
      '2026-01-04T02:00:00.000Z',
      '2026-01-04T13:00:00.000Z',
    ]);
  });

  test('keeps habit wall time across both clock changes, and rolls "exactly now" a week', async () => {
    for (const [now, instant] of [
      ['2026-03-07T15:00:00Z', '2026-03-08T13:00:00.000Z'],
      ['2026-10-31T14:00:00Z', '2026-11-01T14:00:00.000Z'],
      ['2026-03-01T14:00:00Z', '2026-03-08T13:00:00.000Z'],
    ]) {
      const { scheduled } = await syncAt(now, [habit()]);
      expect(own(scheduled).map(r => r.at?.toISOString())).toEqual([instant]);
    }
  });

  test('skips unusable or disabled reminders without blocking valid ones', async () => {
    const { scheduled } = await syncAt('2026-03-07T15:00:00Z', [
      habit({ enabled: false }),
      habit({ time: null }),
      habit({ time: 'invalid' }),
      habit({ timezone: null }),
      habit({ timezone: 'not/an/iana/zone' }),
      habit(),
    ]);
    expect(own(scheduled).map(r => r.id)).toEqual(['0']);
  });

  test('the test notification asks for permission and shows at once', async () => {
    const phone = fake();
    await new NotificationService({ platform: phone.platform }).showNow({ title: 'Debug', body: 'Hello' });
    expect(phone.asked()).toBe(1);
    expect(phone.scheduled).toEqual([{ id: '999999', title: 'Debug', body: 'Hello', day: '', at: null }]);
  });

  test('asks for permission once per run, not after every Today load', async () => {
    const phone = fake();
    const service = new NotificationService({ now: () => new Date('2026-04-27T12:00:00Z'), platform: phone.platform });
    for (let i = 0; i < 3; i++) await service.syncHabits([habit()]);
    expect(phone.asked()).toBe(1);
    expect(phone.scheduled).not.toHaveLength(0);
  });

  test('old alias zones still get reminders', async () => {
    for (const timezone of ['Asia/Calcutta', 'Europe/Kiev']) {
      const { scheduled } = await syncAt('2026-04-27T12:00:00Z', [habit({ timezone, day: 2 })]);
      expect(scheduled).not.toHaveLength(0);
    }
  });

  test("a Strava push cancels only that habit's reminders of that day", async () => {
    const phone = await syncAt('2026-01-04T01:00:00Z', [habit({ id: 'h1', day: 6 }), habit({ id: 'h2', day: 6 })]);
    expect(new Set(own(phone.scheduled).map(r => r.day))).toEqual(new Set(['h1|2026-01-10', 'h2|2026-01-10']));
    const service = new NotificationService({ platform: phone.platform });
    await service.cancelDay('h1', '2026-01-10');
    expect(phone.cancelled).toEqual(phone.scheduled.filter(r => r.day === 'h1|2026-01-10').map(r => r.id));
  });

  test('stops when the session it belongs to has ended', async () => {
    const phone = fake();
    await new NotificationService({ platform: phone.platform }).syncHabits([habit()], { isCurrent: () => false });
    expect(phone.asked()).toBe(0);
    expect(phone.scheduled).toHaveLength(0);
  });
});
