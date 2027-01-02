import { describe, expect, test } from 'bun:test';
import type { HabitOverviewHabitRes } from '../../src/api/zinc';
import { StakesFeature } from '../../src/config/features';
import {
  countLines,
  everydayLines,
  lastCallLines,
  maxPendingReminders,
  moneyLines,
  type PlannedReminder,
  parseReminderTime,
  planReminders,
  reminderTitle,
  wispLines,
  zeroLines,
} from '../../src/services/reminderPlan';

type Made = {
  id?: string;
  stake?: number;
  count?: number;
  enabled?: boolean;
  time?: string | null;
  days?: boolean[] | null;
  timezone?: string | null;
  doneToday?: boolean;
  today?: string | null;
  todayStatus?: string | null;
};
const everyDay = Array<boolean>(7).fill(true);
function habit({
  id = 'h1',
  stake = 1,
  count = 0,
  enabled = true,
  time = '09:00:00',
  days = everyDay,
  timezone = 'Asia/Singapore',
  doneToday = false,
  today = '15-06-2026',
  todayStatus = 'not_applicable',
}: Made = {}): HabitOverviewHabitRes {
  return {
    id,
    name: id,
    notificationTime: time,
    days,
    timezone,
    stake: { amount: stake },
    enabled,
    status: { currentStreak: count, maxStreak: 0, isCompleteToday: doneToday, week: {}, today, todayStatus },
    timeLeftToEodMinutes: 0,
    version: { version: 1, isActive: true },
  } as HabitOverviewHabitRes;
}

// Monday 15 June 2026, 08:00 in Singapore.
const monday8am = new Date(Date.UTC(2026, 5, 15));
const day = (d: number) => `2026-06-${String(d).padStart(2, '0')}T09:00`;
const nine = (d: number) => `2026-06-${String(d).padStart(2, '0')}T21:00`;
const wall = (r: PlannedReminder) =>
  `${r.at.year}-${String(r.at.month).padStart(2, '0')}-${String(r.at.day).padStart(2, '0')}T${String(r.at.hour).padStart(2, '0')}:${String(r.at.minute).padStart(2, '0')}`;
const wallTimes = (plan: PlannedReminder[]) => plan.filter(r => !r.lastCall).map(wall);
const lastCalls = (plan: PlannedReminder[]) => plan.filter(r => r.lastCall).map(wall);
const range = (from: number, to: number) => Array.from({ length: to - from }, (_, i) => day(from + i));

describe('planReminders', () => {
  test('open habit: the next 7 days, in the habit zone', () => {
    const plan = planReminders([habit()], { now: monday8am });
    expect(wallTimes(plan)).toEqual(range(15, 22));
    expect(plan[0].at.zone).toBe('Asia/Singapore');
    expect(plan[0].at.instant.toISOString()).toBe('2026-06-15T01:00:00.000Z');
  });

  test.each(['succeeded', 'skip', 'frozen', 'vacation', 'failed'])('settled today (%s)', todayStatus => {
    expect(wallTimes(planReminders([habit({ todayStatus })], { now: monday8am }))).toEqual(range(16, 22));
  });

  test('isCompleteToday alone also settles today', () => {
    const plan = planReminders([habit({ doneToday: true, todayStatus: null })], { now: monday8am });
    expect(wallTimes(plan)[0]).toBe(day(16));
    expect(wallTimes(plan)).toHaveLength(6);
  });

  test('not_applicable, missing or unknown status stays open', () => {
    for (const todayStatus of ['not_applicable', null, 'pending']) {
      expect(wallTimes(planReminders([habit({ todayStatus })], { now: monday8am }))[0]).toBe(day(15));
    }
  });

  test('override settles today', () => {
    const plan = planReminders([habit()], { now: monday8am, todayStatus: () => 'succeeded' });
    expect(wallTimes(plan)[0]).toBe(day(16));
  });

  test('settled day follows the server date', () => {
    const plan = planReminders([habit({ today: '16-06-2026', todayStatus: 'succeeded' })], { now: monday8am });
    expect(wallTimes(plan).slice(0, 2)).toEqual([day(15), day(17)]);
  });

  test('time already past today starts tomorrow', () => {
    const plan = planReminders([habit()], { now: new Date(Date.UTC(2026, 5, 15, 1, 30)) });
    expect(wallTimes(plan)).toEqual(range(16, 23));
  });

  test('weekly habit past today still gets next week', () => {
    const days = [false, true, false, false, false, false, false];
    const plan = planReminders([habit({ days })], { now: new Date(Date.UTC(2026, 5, 15, 1, 30)) });
    expect(wallTimes(plan)).toEqual([day(22)]);
  });

  test('only scheduled days, Sunday first', () => {
    const days = [false, true, false, true, false, true, false];
    expect(wallTimes(planReminders([habit({ days })], { now: monday8am }))).toEqual([day(15), day(17), day(19)]);
  });

  test('paused, time-less, unscheduled or zone-less habits get nothing', () => {
    const plan = planReminders(
      [
        habit({ id: 'paused', enabled: false }),
        habit({ id: 'no-time', time: null }),
        habit({ id: 'bad-time', time: 'soon' }),
        habit({ id: 'no-days', days: null }),
        habit({ id: 'no-zone', timezone: null }),
        habit({ id: 'bad-zone', timezone: 'not/an/iana/zone' }),
      ],
      { now: monday8am },
    );
    expect(plan).toEqual([]);
  });

  test('sorted soonest first across zones and capped', () => {
    const plan = planReminders(
      [habit({ id: 'late', time: '20:00:00' }), habit({ id: 'early', time: '07:00:00', timezone: 'Asia/Tokyo' })],
      { now: new Date(Date.UTC(2026, 5, 14, 22)), max: 3 },
    );
    expect(plan.map(r => r.habit.id)).toEqual(['late', 'early', 'late']);
  });

  test('crosses month boundaries', () => {
    const plan = planReminders([habit()], { now: new Date(Date.UTC(2026, 5, 30)) });
    expect(wallTimes(plan).at(-1)).toBe('2026-07-06T09:00');
  });

  test('keeps the wall time across a clock change', () => {
    const plan = planReminders([habit({ timezone: 'America/New_York' })], { now: new Date(Date.UTC(2026, 2, 6)) });
    expect(plan.filter(r => !r.lastCall).every(r => r.at.hour === 9 && r.at.minute === 0)).toBe(true);
    expect(plan.filter(r => !r.lastCall).map(r => r.at.instant.getUTCHours())).toContain(13);
    expect(plan.find(r => !r.lastCall)?.at.instant.getUTCHours()).toBe(14);
  });

  test('alias zones work', () => {
    for (const timezone of ['Asia/Calcutta', 'Europe/Kiev']) {
      expect(planReminders([habit({ timezone })], { now: monday8am }).length).toBeGreaterThan(0);
    }
  });
});

describe('last call', () => {
  test('9pm on each open scheduled day, in the habit zone', () => {
    const days = [false, true, false, true, false, true, false];
    expect(lastCalls(planReminders([habit({ days })], { now: monday8am }))).toEqual([nine(15), nine(17), nine(19)]);
  });

  test.each([
    ['18:59:00', true],
    ['19:00:00', true],
    ['19:01:00', false],
    ['20:00:00', false],
  ] as const)('reminder at %s has a last call: %s', (time, has) => {
    expect(lastCalls(planReminders([habit({ time })], { now: monday8am })).length > 0).toBe(has);
  });

  test('gone on a settled day, kept when only the reminder has passed', () => {
    const done = planReminders([habit({ todayStatus: 'succeeded' })], { now: monday8am });
    expect(lastCalls(done)[0]).toBe(nine(16));
    const open = planReminders([habit()], { now: new Date(Date.UTC(2026, 5, 15, 2)) });
    expect(lastCalls(open)[0]).toBe(nine(15));
    expect(wallTimes(open)[0]).toBe(day(16));
  });

  test('under 64: last calls go first, latest first', () => {
    const many = (n: number) => Array.from({ length: n }, (_, i) => habit({ id: `h${i}` }));
    expect(planReminders(many(4), { now: monday8am })).toHaveLength(56);
    const five = planReminders(many(5), { now: monday8am });
    expect(five).toHaveLength(64);
    expect(wallTimes(five)).toHaveLength(35);
    const calls = five.filter(r => r.lastCall);
    expect(calls).toHaveLength(29);
    expect(calls.at(-1)?.at.day).toBe(20);
    const ten = planReminders(many(10), { now: monday8am });
    expect(ten).toHaveLength(maxPendingReminders);
    expect(ten.filter(r => r.lastCall)).toEqual([]);
    expect(ten.at(-1)?.at.day).toBe(21);
  });
});

describe('words', () => {
  const weeks = (habits: HabitOverviewHabitRes[]) =>
    planReminders(habits, { now: monday8am, horizon: 63 * 86_400_000, max: 100000 });
  const ids = (n: number) => Array.from({ length: n }, (_, i) => `h${i}`);

  test('last call, then money, then count', () => {
    StakesFeature.answer(true);
    const staked = planReminders(
      ids(40).map(id => habit({ id, count: 5 })),
      { now: monday8am, max: 100000 },
    );
    const firsts = ids(40).map(id => staked.find(r => r.habit.id === id && !r.lastCall)?.body ?? '');
    expect(firsts.some(b => moneyLines.includes(b))).toBe(true);
    expect(firsts.some(b => countLines(5).includes(b))).toBe(true);
    expect(firsts.filter(b => !moneyLines.includes(b) && !countLines(5).includes(b))).toEqual([]);
    expect(new Set(staked.filter(r => r.lastCall).map(r => r.body))).toEqual(new Set(lastCallLines));
    const free = planReminders(
      ids(40).map(id => habit({ id, stake: 0 })),
      { now: monday8am },
    );
    expect(free.filter(r => moneyLines.includes(r.body))).toEqual([]);
    for (const id of ids(40)) expect(zeroLines).toContain(free.find(r => r.habit.id === id)?.body ?? '');
  });

  test('the count only on the first open day', () => {
    const count = new Set([...countLines(5), ...zeroLines]);
    const plan = weeks([habit({ count: 5, stake: 0 })]);
    expect(countLines(5)).toContain(plan[0].body);
    expect(plan.slice(1).filter(r => count.has(r.body))).toEqual([]);
    const late = planReminders([habit({ count: 5, stake: 0 })], { now: new Date(Date.UTC(2026, 5, 15, 2)) });
    expect(late.filter(r => count.has(r.body))).toEqual([]);
    const done = planReminders([habit({ count: 5, stake: 0, todayStatus: 'succeeded' })], { now: monday8am });
    expect(countLines(5)).toContain(done[0].body);
    for (const n of [1, 2]) {
      const first = planReminders([habit({ count: n, stake: 0 })], { now: monday8am })[0];
      expect([...countLines(n), ...zeroLines]).not.toContain(first.body);
    }
  });

  test('money about 1 day in 3, Wisp about 1 in 8 and never on a last call', () => {
    StakesFeature.answer(true);
    const plan = weeks(ids(6).map(id => habit({ id, count: 1 })));
    const normal = plan.filter(r => !r.lastCall);
    const money = normal.filter(r => moneyLines.includes(r.body)).length;
    expect(money / normal.length).toBeGreaterThanOrEqual(0.22);
    expect(money / normal.length).toBeLessThanOrEqual(0.45);
    const wisp = plan.filter(r => r.title.startsWith('Wisp: '));
    expect(wisp.length / (normal.length - money)).toBeGreaterThanOrEqual(0.06);
    expect(wisp.length / (normal.length - money)).toBeLessThanOrEqual(0.2);
    expect(wisp.filter(r => r.lastCall)).toEqual([]);
    expect(wisp.every(r => wispLines.includes(r.body))).toBe(true);
    expect(wisp[0].title).toBe(`Wisp: ${wisp[0].habit.name}`);
  });

  test('stakes off: no money lines', () => {
    StakesFeature.answer(false);
    const plan = weeks(ids(6).map(id => habit({ id, count: 1 })));
    expect(plan.filter(r => moneyLines.includes(r.body))).toEqual([]);
  });

  test('up to 13 everyday lines on one day are all different; more repeat one', () => {
    expect(everydayLines).toHaveLength(13);
    const byDay = (n: number) => {
      const out = new Map<number, string[]>();
      for (const r of weeks(ids(n).map(id => habit({ id, stake: 0, count: 1 })))) {
        if (!everydayLines.includes(r.body)) continue;
        const key = r.at.day + 100 * r.at.month;
        out.set(key, [...(out.get(key) ?? []), r.body]);
      }
      return [...out.values()];
    };
    for (const n of [2, 13]) {
      const days = byDay(n);
      expect(days.some(b => b.length >= n - 2)).toBe(true);
      for (const b of days) expect(new Set(b).size).toBe(b.length);
    }
    const over = byDay(20).filter(b => b.length > 13);
    expect(over.length).toBeGreaterThan(0);
    for (const b of over) expect(new Set(b).size).toBe(13);
  });

  test('titles', () => {
    expect(reminderTitle('Morning run')).toBe('Morning run. You in?');
    expect(reminderTitle('Read!')).toBe('Read! You in?');
    expect(reminderTitle('Practise piano scales')).toBe('Practise piano scales');
    expect(reminderTitle('Walk the dog at 7am')).toBe('Walk the dog at 7am. You in?');
    expect(reminderTitle('Walk the dog at 7 am')).toBe('Walk the dog at 7 am');
    expect(reminderTitle(null)).toBe('Habit. You in?');
  });

  test('no dash, streak talk, butterfly or money words', () => {
    const lines = [...everydayLines, ...lastCallLines, ...moneyLines, ...zeroLines, ...wispLines, ...countLines(12)];
    for (const line of lines) expect(line).not.toMatch(/—|streak|in a row|🦋|\$|\d+\.\d/);
  });
});

test('parseReminderTime', () => {
  expect(parseReminderTime('07:05:00')).toEqual([7, 5]);
  expect(parseReminderTime('07:05')).toEqual([7, 5]);
  expect(parseReminderTime('7')).toBeNull();
  expect(parseReminderTime(null)).toBeNull();
});
