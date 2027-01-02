import { expect, test } from 'bun:test';
import type { HabitExecutionRes, HabitOverviewResponse, ReorderHabitsRes } from '../../src/api/zinc';
import { Err, Ok, Problem, type Result } from '../../src/core/problem';
import { DashboardController } from '../../src/features/dashboard/dashboardController';

function fake(stale = false) {
  const data = {
    status: 'not_applicable',
    after: 'succeeded',
    orders: [] as string[][],
    fail: 0,
    hold: Promise.resolve(),
    calls: 0,
    loads: 0,
    old: false,
  };
  let order = ['A', 'X', 'B', 'Y', 'C'];
  const overview = (): HabitOverviewResponse => ({
    totalSkip: 2,
    usedSkip: 0,
    habits: order.map((id, i) => ({
      id,
      enabled: true,
      days: Array(7).fill(true),
      sortOrder: data.old ? null : i,
      version: { id, version: 1, isActive: true },
      stake: { amount: 0 },
      timeLeftToEodMinutes: 30,
      proof: 'strava',
      canUndo: true,
      status: {
        week: {},
        today: '09-11-2026',
        todayStatus: id === 'X' || id === 'Y' ? 'succeeded' : data.status,
        currentStreak: 0,
        maxStreak: 0,
        isCompleteToday: false,
      },
    })),
  });
  let result: Result<HabitExecutionRes> = new Ok({
    id: '1',
    habitVersionId: 'A',
    paymentProcessed: false,
    settledBy: 'manual',
  });
  const complete = async () => {
    data.calls++;
    data.status = data.after;
    return result;
  };
  const habits = {
    overview: async () => {
      data.loads++;
      return new Ok(overview());
    },
    reorder: async (_id: string, ids: string[]): Promise<Result<ReorderHabitsRes>> => {
      data.orders.push(ids);
      await data.hold;
      if (data.fail) return new Err(Problem.local('Failed', { status: data.fail }));
      order = ids;
      return new Ok({ habitIds: ids });
    },
  };
  let deviceWrites = 0;
  const session = {
    userId: 'qa',
    generation: 1,
    auth: { zincAccessToken: async () => null },
    syncDevice: async () => {
      deviceWrites++;
    },
    habits,
    executions: { complete, skip: complete, undoComplete: async () => new Ok(undefined) },
    takeCachedOverview: () => (stale ? overview() : null),
    cachedOverviewStale: stale,
    takeOverviewPrefetch: () => null,
    cache: { saveOverview: async () => {} },
  };
  const c = new DashboardController(session);
  return {
    data,
    c,
    writes: () => deviceWrites,
    answer: (r: Result<HabitExecutionRes>) => {
      result = r;
    },
  };
}
test('device work waits for the first frame and uses the latest overview once', async () => {
  const f = fake();
  await f.c.load();
  await f.c.load(true);
  expect(f.writes()).toBe(0);
  f.c.startDeviceSync();
  f.c.startDeviceSync();
  expect(f.writes()).toBe(3);
  await f.c.load(true);
  expect(f.writes()).toBe(6);
});

for (const type of ['entity_not_found', 'habit_day_not_open', 'different']) {
  test(`404 ${type}`, async () => {
    const f = fake();
    f.answer(
      new Err(Problem.local('Raw', { type: `https://errors.test/docs/${type}`, status: 404, traceId: 'trace' })),
    );
    await f.c.load();
    await f.c.act(f.c.habits[0], 'tick');
    expect(f.c.actionError?.problem.title).toBe(type === 'different' ? 'Raw' : undefined);
    expect(f.data.loads).toBe(type === 'different' ? 1 : 2);
  });
}
test('open after refresh shows kind copy and keeps the trace', async () => {
  const f = fake();
  f.data.after = 'not_applicable';
  f.answer(
    new Err(Problem.local('Raw', { type: 'https://errors.test/docs/entity_not_found', status: 404, traceId: 'trace' })),
  );
  await f.c.load();
  await f.c.act(f.c.habits[0], 'tick');
  expect(f.c.actionError?.problem).toMatchObject({
    title: 'Can’t tick this one right now. Try again soon.',
    type: 'neon:busy',
    traceId: 'trace',
  });
});
test('Strava and manual completion offers', async () => {
  for (const settledBy of ['strava', 'manual']) {
    const f = fake();
    f.answer(new Ok({ id: '1', habitVersionId: 'A', paymentProcessed: false, settledBy }));
    await f.c.load();
    await f.c.act(f.c.habits[0], 'tick');
    expect(f.c.undoOffer?.by).toBe(settledBy === 'manual' ? null : 'Strava');
  }
});
test('stale cache blocks check-in', async () => {
  const f = fake(true);
  await f.c.act(f.c.habits[0], 'tick');
  expect(f.data.calls).toBe(0);
  await f.c.load();
  await f.c.act(f.c.habits[0], 'tick');
  expect(f.data.calls).toBe(1);
});
const rows = (c: DashboardController) => c.plan.todo.map(item => item.habit.id);
test('one save at a time with the latest order and hidden slots', async () => {
  const f = fake(),
    hold = Promise.withResolvers<void>();
  f.data.hold = hold.promise;
  await f.c.load();
  f.c.reorder(['C', 'A', 'B']);
  expect(rows(f.c)).toEqual(['C', 'A', 'B']);
  f.c.reorder(['B', 'C', 'A']);
  f.c.reorder(['A', 'C', 'B']);
  expect(f.data.orders).toEqual([['C', 'X', 'A', 'Y', 'B']]);
  hold.resolve();
  await Bun.sleep(0);
  expect(f.data.orders).toEqual([
    ['C', 'X', 'A', 'Y', 'B'],
    ['A', 'X', 'C', 'Y', 'B'],
  ]);
  expect(rows(f.c)).toEqual(['A', 'C', 'B']);
  expect(f.data.loads).toBe(2);
});
test('failed reorder rolls back, 400 reloads, older zinc disables', async () => {
  for (const status of [400, 503]) {
    const f = fake();
    f.data.fail = status;
    await f.c.load();
    f.c.reorder(['C', 'A', 'B']);
    await Bun.sleep(0);
    expect(rows(f.c)).toEqual(['A', 'B', 'C']);
    expect(f.c.takeToast()?.problem.status).toBe(status);
    expect(f.c.takeToast()).toBeNull();
    expect(f.data.loads).toBe(status === 400 ? 2 : 1);
  }
  const f = fake();
  f.data.old = true;
  await f.c.load();
  f.c.reorder(['C', 'A', 'B']);
  expect(f.data.orders).toEqual([]);
});
