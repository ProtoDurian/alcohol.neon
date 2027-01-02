import { expect, test } from 'bun:test';
import type { HabitOverviewHabitRes as Habit } from '../../src/api/zinc';
import {
  circleOrder,
  myMember,
  perfectWeek,
  ringValue,
  type WeekDay,
  weekLine,
  weekTitle,
} from '../../src/features/dashboard/circleWeek';
import { formatMoney, owedFromRes } from '../../src/features/dashboard/owed';
import {
  buildTodayPlan,
  justDone,
  leftToGo,
  proofLabel,
  rowStreak,
  skipConfirmMessage,
  sortTimeLabel,
  sortTimeOf,
  stakeLine,
  stakeShort,
} from '../../src/features/dashboard/todayPlan';
import { vacationStatusFor, vacationsStartingIn } from '../../src/features/vacation/vacationController';

function habit(id: string, habitTime?: string, status = 'not_applicable', enabled = true, due = true): Habit {
  return {
    id,
    habitTime,
    enabled,
    days: [false, due],
    stake: { amount: 1, currency: 'USD' },
    version: { id: `v-${id}`, version: 1, isActive: true },
    timeLeftToEodMinutes: 120,
    status: {
      today: '09-11-2026',
      todayStatus: status,
      currentStreak: 0,
      maxStreak: 0,
      isCompleteToday: false,
      week: {},
    },
  };
}
const loadedAt = new Date(2026, 10, 9, 18);

test('server weekday wins over device day and legacy completion fields', () => {
  const deviceDay = new Date().getDay();
  const serverDay = (deviceDay + 1) % 7;
  const h = habit('read');
  h.days = Array.from({ length: 7 }, (_, i) => i === serverDay);
  h.status.today = `${String(4 + serverDay).padStart(2, '0')}-01-2026`;
  h.status.isCompleteToday = true;
  h.status.week = {
    sunday: 'skip',
    monday: 'skip',
    tuesday: 'skip',
    wednesday: 'skip',
    thursday: 'skip',
    friday: 'skip',
    saturday: 'skip',
  };
  expect(buildTodayPlan([h], loadedAt).todo).toHaveLength(1);
  h.days = Array.from({ length: 7 }, (_, i) => i === deviceDay);
  expect(buildTodayPlan([h], loadedAt).items).toHaveLength(0);
  h.status.today = null;
  expect(buildTodayPlan([h], loadedAt).items[0].state).toBe('unknown');
});

test('streak stays visible on protected days and hides on misses and pauses', () => {
  const rows = ['not_applicable', 'succeeded', 'vacation', 'skip', 'frozen', 'failed', 'not_applicable'].map(
    (status, i) => {
      const h = habit(String(i), undefined, status, i !== 6);
      h.status.currentStreak = 11 + i;
      return h;
    },
  );
  expect(buildTodayPlan(rows, loadedAt).items.map(rowStreak)).toEqual([11, 12, 13, 14, 15, 0, 0]);
});
const ids = (items: ReturnType<typeof buildTodayPlan>['items']) => items.map(i => i.habit.id);
test('clock, proof and stake labels', () => {
  for (const [time, m] of [
    ['00:00', 0],
    ['11:59:59', 719],
    ['23:59', 1439],
    ['25:00', null],
    ['12:60', null],
    ['', null],
  ] as const)
    expect(sortTimeOf(habit('a', time))).toBe(m);
  const h = { ...habit('a'), notificationTime: '07:05:00', proof: 'strava' };
  expect(sortTimeLabel(h)).toBe('07:05');
  expect(sortTimeOf({ ...h, habitTime: '19:00' })).toBe(1140);
  expect(sortTimeOf({ ...h, habitTime: 'bad' })).toBe(425);
  expect(proofLabel(h)).toBe('Strava');
  expect(proofLabel({ ...h, proof: 'nfc' })).toBe('NFC tag');
  expect(proofLabel(habit('a'))).toBeNull();
  expect(stakeShort(h, true)).toBe('$1 at stake');
  expect(stakeLine(h, true)).toBe('USD 1.00 to charity if you miss');
  expect(stakeShort(h, false)).toBeNull();
});
test('time, user rank, id and server order', () => {
  const list = [
    habit('none-b'),
    habit('nine-z', '09:00'),
    habit('nine-y', '09:00:00'),
    { ...habit('nine-a'), notificationTime: '09:00' },
    habit('seven', '07:00'),
    habit('none-a'),
  ].map((h, i) => ({ ...h, sortOrder: [0, 5, 5, 6, 9, 1][i] }));
  expect(ids(buildTodayPlan(list, loadedAt).items)).toEqual([
    'seven',
    'nine-y',
    'nine-z',
    'nine-a',
    'none-b',
    'none-a',
  ]);
  const old = ['m', 'z', 'a'].map(id => habit(id));
  expect(ids(buildTodayPlan(old, loadedAt).items)).toEqual(['m', 'z', 'a']);
  expect(ids(buildTodayPlan(old, loadedAt, undefined, ['a', 'z', 'm']).items)).toEqual(['a', 'z', 'm']);
});
test('done keep their place, paused only on scheduled days', () => {
  const plan = buildTodayPlan(
    [
      habit('eve', '20:00'),
      habit('done', '08:00', 'succeeded'),
      habit('rest', '07:00', 'not_applicable', true, false),
      habit('missed', '10:00', 'failed'),
      habit('paused-today', '09:00', 'not_applicable', false),
      habit('paused-rest', undefined, 'not_applicable', false, false),
    ],
    loadedAt,
  );
  expect(ids(plan.items)).toEqual(['done', 'paused-today', 'missed', 'eve']);
  expect(ids(plan.todo)).toEqual(['eve']);
  expect(ids(plan.done)).toEqual(['done', 'missed']);
  expect(plan.scheduled).toBe(3);
});
test('next follows planned time, deadline follows zinc, acknowledged skip wins', () => {
  const early = { ...habit('early', '07:00'), timeLeftToEodMinutes: 600 };
  const late = { ...habit('late', '21:00'), timeLeftToEodMinutes: 30 };
  const plan = buildTodayPlan([late, early, habit('done', '06:00', 'succeeded')], new Date(2026, 10, 9, 6));
  expect(plan.next?.deadline).toEqual(new Date(2026, 10, 9, 16));
  const deadline = new Date('2026-11-09T10:15:00Z');
  const next = buildTodayPlan([early, { ...late, todayDeadlineUtc: deadline }], loadedAt, h =>
    h.id === 'early' ? 'skip' : h.status.todayStatus,
  );
  expect(next.next?.deadline).toEqual(deadline);
  expect(next.done[0].state).toBe('skipped');
});
test('sign and skips', () => {
  expect([
    leftToGo(0, 0, true),
    leftToGo(0, 3, false),
    leftToGo(2, 2, true),
    leftToGo(1, 3, false),
    leftToGo(10, 11, false),
    leftToGo(11, 12, false),
  ]).toEqual(['nothing due', 'all done!', 'start here', 'one to go', 'ten to go', '11 to go']);
  expect(skipConfirmMessage(3, 5)).toBe('This uses 1 skip. You’ll have 2 of 5 left this month.');
  expect(skipConfirmMessage(1, 5)).toBe('This uses your last skip this month.');
});
test('circle and faces order, ring bounds, own count', () => {
  const friends = ['Mei', 'Jim', 'Sam', 'Ana', 'Ben', 'Kai', 'Zoe'].map((name, i) => ({
    name,
    percent: [0, 100, 0, 50, 75, 25, 100][i],
    rest: i === 2,
  }));
  expect(circleOrder(friends).map(f => f.name)).toEqual(['Ben', 'Ana', 'Kai', 'Mei', 'Jim', 'Zoe', 'Sam']);
  expect(circleOrder(friends, true).map(f => f.name)).toEqual(['Jim', 'Zoe', 'Ben', 'Ana', 'Kai', 'Mei', 'Sam']);
  expect([0, 1, 3, 40, 92, 97, 99, 100].map(ringValue)).toEqual([0, 0.08, 0.08, 0.4, 0.92, 0.92, 0.92, 1]);
  const plan = buildTodayPlan(
    ['skip', 'vacation', 'failed', 'succeeded', 'frozen', 'not_applicable'].map(s => habit(s, undefined, s)),
    loadedAt,
  );
  expect(myMember(plan).percent).toBe(25);
});
test('week copy respects rest days and freeze limits', () => {
  const p = 'perfect',
    o = 'pending',
    r = 'rest',
    n = 'notPerfect';
  const line = (days: WeekDay[], today: number, earns = true, full = false) => weekLine({ days, today, earns }, full);
  expect(weekTitle([r, p, p, p, p, p, r])).toBe('Perfect week!');
  expect(weekTitle([p, p, p, p, o, o, o])).toBe('4 perfect days');
  expect(weekTitle([p, n, o, o, o, o, o])).toBe('1 perfect day');
  expect(line([p, p, p, o, o, o, o], 3)).toBe('Finish today for number 4.');
  expect(line([p, n, p, o, o, o, o], 3)).toBe('A new week starts Sunday.');
  expect(line([p, p, p, p, p, p, p], 6)).toBe('Your freeze comes when the week ends.');
  expect(line([p, p, p, p, p, p, p], 6, true, true)).toBe('Your freezes are full.');
  expect(line([p, p, p, p, p, p, p], 6, false)).toBe('Every day done.');
  expect(line([p, p, p, p, p, o, o], 4)).toBe('Day complete. 5 perfect days so far, 2 more to earn a freeze.');
  expect(line([r, o, o, o, o, o, r], 0, false)).toBe('Rest day. 5 days to go for a perfect week.');
  expect(line([r, r, r, r, r, r, r], 0)).toBe('Nothing due this week.');
  expect(perfectWeek({ eligible: true, earnsThisWeek: true, balance: 0, cap: 1, days: [] })).toBeNull();
});
test('owed oldest first, declined vs missing card, empty balance', () => {
  const run = {
    habitId: 'h-run',
    habitName: 'Run',
    localDate: '2026-11-02',
    amount: '5.00',
    state: 'couldNotCharge',
    reason: 'chargeFailed',
  };
  const owed = owedFromRes({
    total: '17.50',
    currency: 'USD',
    items: [run, { habitId: 'h-read', habitName: 'Read', state: 'charging' }],
  });
  expect(owed.total).toBe(17.5);
  expect(owed.items.map(i => i.habitName)).toEqual(['Run', 'Read']);
  expect(owed.items[0].date).toEqual(new Date(2026, 10, 2));
  expect(owed.couldntCharge).toHaveLength(1);
  expect(owed.needsCard).toBeFalse();
  expect(owedFromRes({ items: [run, { ...run, reason: 'noCard' }] }).needsCard).toBeTrue();
  expect(formatMoney(owedFromRes({}).total, null, true)).toBe('$0.00');
});
test('vacation inclusive, missing dates, start year only', () => {
  const v = { id: 'v', startDate: '30-12-2025', endDate: '04-01-2026' };
  for (const [d, s] of [
    [-2, 'upcoming'],
    [-1, 'active'],
    [4, 'active'],
    [5, 'ended'],
  ] as const)
    expect(vacationStatusFor(v, new Date(2026, 0, d))).toBe(s);
  expect(vacationStatusFor({ ...v, startDate: 'bad' })).toBe('upcoming');
  expect(vacationStatusFor({ ...v, endDate: null }, new Date(2026, 0, 5))).toBe('active');
  const list = [v, { ...v, startDate: '10-03-2026' }, { ...v, startDate: '28-12-2026', endDate: '05-01-2027' }];
  expect([2025, 2026, 2027].map(y => vacationsStartingIn(list, y))).toEqual([1, 2, 0]);
});

test('a check-in just accepted keeps its place, and one from elsewhere does not', () => {
  const plan = buildTodayPlan(
    [habit('ours', '07:00', 'succeeded'), habit('elsewhere', '08:00', 'succeeded'), habit('failed', '09:00')],
    new Date(),
  );
  expect(justDone(plan.items, ['ours', 'failed'], [])).toEqual(['ours']);
  expect(justDone(plan.items, ['ours'], ['ours'])).toEqual([]);
  expect(justDone(plan.items, [], [])).toEqual([]);
});
