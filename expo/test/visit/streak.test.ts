import { expect, test } from 'bun:test';
import { formatStandardDate } from '../../src/core/dateFormat';
import { Err, Ok, Problem } from '../../src/core/problem';
import { VisitController, VisitGreeting, visitsOf } from '../../src/features/visit/visitController';
import {
  computeVisitStreak,
  plusDays,
  type VisitVacation,
  visitNumber,
  visitNumberSize,
  visitSheetState,
  visitToday,
} from '../../src/features/visit/visitStreak';

const today = new Date(2026, 11, 21);
const ago = (n: number) => plusDays(today, -n);
const streak = (days: number[], vacations: VisitVacation[] = []) => computeVisitStreak(days.map(ago), today, vacations);
test('first, missed, repeated and unordered dates', () => {
  expect(streak([0])).toMatchObject({ current: 1, best: 1, previousVisit: null });
  expect(streak([0]).last7Days.map(d => d.ticked)).toEqual([false, false, false, false, false, false, true]);
  expect(streak([13, 12, 11, 10, 0])).toMatchObject({ current: 1, best: 4, daysOff: 9 });
  expect(streak([2, 1]).current).toBe(2);
  expect(streak([3, 2]).current).toBe(0);
  expect(streak([0, 2, 1, 2])).toMatchObject({ current: 3, best: 3 });
});
test('only a full vacation bridges the gap', () => {
  const s = streak([6, 5, 4, 0], [{ start: ago(3), end: ago(1) }]);
  expect(s).toMatchObject({ current: 4, best: 4 });
  expect(s.last7Days.map(d => d.ticked)).toEqual([true, true, true, false, false, false, true]);
  expect(s.last7Days.map(d => d.vacation)).toEqual([false, false, false, true, true, true, false]);
  expect(streak([5, 4], [{ start: ago(3), end: ago(-2) }]).current).toBe(2);
  expect(streak([6, 5], [{ start: ago(4), end: ago(3) }]).current).toBe(0);
  expect(streak([6, 5], [{ start: ago(-10), end: ago(-12) }]).current).toBe(0);
  expect(streak([6, 5, 0], [{ start: ago(4), end: ago(2) }]).current).toBe(1);
});
test('configured timezone across midnight', () => {
  expect(visitToday('Asia/Singapore', new Date('2026-12-21T15:59:00Z'))).toEqual(today);
  expect(visitToday('Asia/Singapore', new Date('2026-12-21T16:00:00Z'))).toEqual(ago(-1));
  expect(visitToday('America/Los_Angeles', new Date('2026-12-22T07:30:00Z'))).toEqual(today);
});
test('card greetings and sheet state precedence', () => {
  const greeting = (days: number[], first = false) => new VisitGreeting(streak(days), first, false);
  expect(greeting([0], true).legend).toBe('New: visit streak');
  expect(greeting([0], true).subtitle(9)).toBe('Habit streaks stay separate.');
  expect(greeting([0, 2]).subtitle(9)).toBe('Welcome back after 1 day off.');
  expect(greeting([0, 10]).subtitle(9)).toBe('Welcome back after 9 days away.');
  const g = greeting([0, 1, 2, 3, 4]);
  expect([g.subtitle(9), g.subtitle(14), g.subtitle(19)]).toEqual([
    'Good morning!',
    'Good afternoon!',
    'Good evening!',
  ]);
  expect(g.from).toBe(4);
  expect(greeting([0, 10]).from).toBe(1);
  expect(visitSheetState(null, 12, true).line).toBe('Getting your streak…');
  expect(visitSheetState(streak([0, 1]), 2, true).line).toBe('Saved on this phone.');
  expect(visitSheetState(streak([0, 3]), 1, false).line).toBe('Welcome back! Day 1 again.');
  expect(visitSheetState(g.streak, 5, false).line).toBe('Your best yet!');
  expect(visitSheetState(g.streak, 12, false).line).toBe('Come back tomorrow for day 6.');
  expect([999, 1024, 10000, 1234567].map(visitNumber)).toEqual(['999', '1,024', '10,000', '1,234,567']);
  for (const [n, page, card, row] of [
    [1, 150, 42, 28],
    [12, 150, 42, 28],
    [128, 100, 42, 28],
    [1024, 64, 34, 24],
    [10000, 52, 30, 22],
    [123456, 52, 30, 22],
  ]) {
    expect([visitNumberSize(n, 'page'), visitNumberSize(n, 'card'), visitNumberSize(n, 'row')]).toEqual([
      page,
      card,
      row,
    ]);
  }
});
function fake() {
  const clock = { date: today, offline: false };
  const dates: Date[] = [],
    calls: Date[] = [],
    away: VisitVacation[] = [];
  let data: string | null = null;
  const storage = {
    read: async () => data,
    write: async (_key: string, value: string | null) => {
      data = value;
    },
  };
  const error = new Err(Problem.network(new Error('off')));
  const answer = () => {
    const s = computeVisitStreak(dates, clock.date, away);
    return new Ok({
      current: s.current,
      best: s.best,
      lastVisit: s.lastVisit && formatStandardDate(s.lastVisit),
      previousVisit: s.previousVisit && formatStandardDate(s.previousVisit),
    });
  };
  const visits = {
    record: async (_id: string, d: Date) => {
      calls.push(d);
      if (clock.offline) return error;
      if (d < plusDays(clock.date, -30)) return new Err(Problem.local('Invalid', { status: 400 }));
      dates.push(d);
      return answer();
    },
    streak: async () => (clock.offline ? error : answer()),
  };
  const vacations = {
    list: async () =>
      clock.offline
        ? error
        : new Ok(
            away.map((v, i) => ({
              id: String(i),
              startDate: formatStandardDate(v.start),
              endDate: formatStandardDate(v.end),
            })),
          ),
  };
  const session = { visits, vacations, userId: 'qa1', config: { timezone: 'Asia/Singapore' } };
  const launch = () => new VisitController(session, () => clock.date, storage);
  return { clock, dates, calls, away, session, launch };
}
test('Today and Me share one count until the next sign-in', () => {
  const session = { ...fake().session, generation: 1 };
  const today = visitsOf(session);
  expect(visitsOf(session)).toBe(today);
  session.generation = 2;
  expect(visitsOf(session)).not.toBe(today);
});
test('same day, next open and restart', async () => {
  const f = fake(),
    v = f.launch();
  await v.open();
  expect(v.greeting?.first).toBeTrue();
  await v.open();
  expect(f.calls).toEqual([today]);
  f.clock.date = ago(-1);
  await v.open();
  expect(v.greeting?.from).toBe(1);
  const next = f.launch();
  await next.open();
  expect(next.greeting?.from).toBe(2);
  expect(f.calls).toEqual([today, ago(-1)]);
});
test('offline opens queue exact dates, oldest first without repeats', async () => {
  const f = fake();
  f.clock.date = ago(2);
  await f.launch().open();
  f.clock.offline = true;
  f.clock.date = ago(1);
  const v = f.launch();
  await v.open();
  expect(v.greeting?.subtitle(9)).toBe('Saved on this phone.');
  f.clock.date = today;
  await v.open();
  expect(v.greeting?.count).toBe(3);
  f.clock.offline = false;
  f.calls.length = 0;
  const synced = f.launch();
  await synced.refresh();
  await synced.refresh();
  expect(f.calls).toEqual([ago(1), today]);
  expect(synced.streak?.current).toBe(3);
});
test('refused old date drops from queue', async () => {
  const f = fake();
  f.clock.date = ago(50);
  f.clock.offline = true;
  await f.launch().open();
  f.clock.date = today;
  f.clock.offline = false;
  const v = f.launch();
  await v.open();
  await v.refresh();
  expect(f.dates).toEqual([today]);
  expect(f.calls).toEqual([ago(50), ago(50), today]);
});
test('first phone waits for zinc and keeps vacation offline', async () => {
  const f = fake();
  f.dates.push(ago(6), ago(5), ago(4));
  f.away.push({ start: ago(3), end: ago(1) });
  const v = f.launch(),
    counts: (number | null)[] = [];
  v.subscribe(() => counts.push(v.loading ? null : (v.streak?.current ?? null)));
  await v.open();
  expect(counts).toEqual([null, 4]);
  expect(v.greeting?.first).toBeFalse();
  expect(v.daysUsed).toBe(4);
  f.clock.offline = true;
  f.clock.date = ago(-1);
  const next = f.launch();
  await next.open();
  expect(next.greeting?.count).toBe(5);
});
