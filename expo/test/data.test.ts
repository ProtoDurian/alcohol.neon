import { expect, test } from 'bun:test';
import { ApiClient } from '../src/api/client';
import { decodeHabitExecutionRes } from '../src/api/zinc';
import { Problem } from '../src/core/problem';
import { isNoOpenDay, settledByOtherProof } from '../src/data/execution';
import { repositories } from '../src/data/repositories';

function fixture(reply: (url: URL, init: RequestInit) => unknown) {
  const calls: { url: URL; init: RequestInit }[] = [];
  const api = new ApiClient(
    'https://example.test',
    async () => 'token',
    undefined,
    async (path, init) => {
      const url = new URL(path);
      calls.push({ url, init });
      const result = reply(url, init);
      return result instanceof Response ? result : Response.json(result);
    },
  );
  return { ...repositories(api), calls };
}
const cards = Array.from({ length: 105 }, (_, i) => ({
  id: `h${i}`,
  enabled: true,
  stake: { amount: 0 },
  status: { currentStreak: 0, maxStreak: 0, isCompleteToday: false, week: {} },
  timeLeftToEodMinutes: 60,
  version: { id: 'v1', version: 1, isActive: true },
}));
for (const count of [3, 25, 100, 105]) {
  test(`overview reads ${count} habits with first-page totals`, async () => {
    const repo = fixture(url => {
      const skip = Number(url.searchParams.get('Skip'));
      return {
        habits: cards.slice(skip, Math.min(skip + 100, count)),
        usedSkip: skip ? 0 : 2,
        totalSkip: 5,
        totalDebt: '7.00',
      };
    });
    const result = await repo.habits.overview('u1');
    if (!result.ok) throw result.problem;
    expect(result.value.habits?.map(h => h.id)).toEqual(cards.slice(0, count).map(h => h.id));
    expect(result.value.usedSkip).toBe(2);
    expect(result.value.habits?.[0].sortOrder).toBeNull();
    expect(repo.calls.map(c => c.url.search)).toEqual(
      count >= 100 ? ['?Limit=100&Skip=0', '?Limit=100&Skip=100'] : ['?Limit=100&Skip=0'],
    );
  });
}
test('duplicate pages terminate and a failed second page fails the entire call', async () => {
  const first = { habits: cards.slice(0, 100), usedSkip: 1, totalSkip: 3 };
  const repeat = fixture(() => first);
  const result = await repeat.habits.overview('u1');
  expect(repeat.calls).toHaveLength(2);
  if (result.ok) expect(result.value.habits).toHaveLength(100);
  const failure = fixture(url => (url.searchParams.get('Skip') === '0' ? first : new Response(null, { status: 503 })));
  expect((await failure.habits.overview('u1')).ok).toBeFalse();
  const mixed = fixture(url => (url.searchParams.get('Skip') === '0' ? first : { ...first, habits: cards.slice(99) }));
  const deduped = await mixed.habits.overview('u1');
  if (deduped.ok) expect(deduped.value.habits).toHaveLength(105);
});
test('flat config update includes settled days and ignores invalid dates', async () => {
  const repo = fixture(() => ({
    id: 'c1',
    timezone: 'Asia/Singapore',
    settledChecks: [
      { habitId: 'h1', date: '06-01-2026', status: 'frozen' },
      { habitId: 'h2', date: '31-02-2026', status: 'missed' },
    ],
  }));
  const res = await repo.configs.update('c1', { timezone: 'Asia/Singapore' });
  if (!res.ok) throw res.problem;
  expect(res.value.settledChecks).toEqual([{ habitId: 'h1', date: new Date(2026, 0, 6), status: 'frozen' }]);
  expect(repo.calls[0].init.body).toBe('{"timezone":"Asia/Singapore","defaultCharityId":null}');
});
test('public lists keep query casing and omit nulls', async () => {
  const repo = fixture(url => (url.pathname.endsWith('countries') ? ['SG', 'US'] : []));
  const res = await repo.charities.supportedCountries();
  if (res.ok) expect(res.value).toEqual(['SG', 'US']);
  await repo.causes.list({ key: 'food', limit: 4 });
  expect(repo.calls[1].url.search).toBe('?Key=food&Limit=4');
  expect(new Headers(repo.calls[1].init.headers).has('authorization')).toBeFalse();
});
test('habit writes drop deadline, ticks send JSON, visits use standard dates', async () => {
  const repo = fixture(() => ({
    id: 'v1',
    habitId: 'h1',
    habitVersionId: 'v1',
    paymentProcessed: false,
    current: 1,
    best: 1,
    version: 1,
  }));
  await repo.habits.create('u1', { task: 'Run', deadlineTime: '12:00' });
  expect(JSON.parse(String(repo.calls[0].init.body))).not.toHaveProperty('deadlineTime');
  await repo.executions.complete('u1', 'v1');
  expect(repo.calls[1].init.body).toBe('{}');
  await repo.visits.record('u1', new Date(2026, 0, 6));
  expect(repo.calls[2].init.body).toBe('{"date":"06-01-2026"}');
});
test('only known missing-day responses trigger reload', () => {
  expect(isNoOpenDay(new Problem('missing', { status: 404, type: 'entity_not_found' }))).toBeTrue();
  expect(isNoOpenDay(new Problem('missing', { status: 404 }))).toBeFalse();
  expect(
    settledByOtherProof(
      decodeHabitExecutionRes({ id: 'e1', habitVersionId: 'v1', settledBy: 'manual', paymentProcessed: false }),
    ),
  ).toBeNull();
});
test('invite codes are encoded and a missing relation defaults to friend', async () => {
  const repo = fixture(() => new Response(null, { status: 204 }));
  const res = await repo.friends.acceptInvite('u1', 'a/b');
  expect(repo.calls[0].url.pathname).toEndWith('/a%2Fb/accept');
  if (res.ok) expect(res.value).toBe('friend');
});
test('vacations, balances, consent and store CTA tolerate absent optional fields', async () => {
  const repo = fixture(url => {
    if (url.pathname.endsWith('/cta')) return { variant: 'future', tier: 'free' };
    if (url.pathname.endsWith('/consent')) return { hasPaymentConsent: false };
    if (url.pathname.includes('Protection')) return { balance: 2, cap: 3 };
    return [{ id: 'v1', startDate: '06-01-2026', endDate: '07-01-2026' }];
  });
  const vacations = await repo.vacations.list('u1', { year: 2026 });
  if (!vacations.ok) throw vacations.problem;
  expect(vacations.value[0].startDate).toBe('06-01-2026');
  const balance = await repo.protections.balance('u1');
  if (!balance.ok) throw balance.problem;
  expect(balance.value.userId).toBeNull();
  const consent = await repo.payments.consent('u1');
  if (!consent.ok) throw consent.problem;
  expect(consent.value.consentId).toBeNull();
  const cta = await repo.subscriptions.cta('u1', { platform: 'android' });
  if (!cta.ok) throw cta.problem;
  expect(cta.value.variant).toBe('future');
  expect(repo.calls[3].url.searchParams.get('storeBilling')).toBe('true');
});
test('NFC resolution reads the current version with or without an execution', async () => {
  const repo = fixture(url => ({
    tag: { id: 't1', userId: 'u1', habitId: 'h1' },
    habitVersion: { id: 'v1', habitId: 'h1', version: 2 },
    today: '06-01-2026',
    todayExecution: url.pathname.endsWith('t1') ? { id: 'e1', habitVersionId: 'v1', paymentProcessed: false } : null,
  }));
  const done = await repo.nfcTags.resolve('u1', 't1');
  if (!done.ok) throw done.problem;
  expect(done.value.todayExecution?.habitVersionId).toBe('v1');
  const open = await repo.nfcTags.resolve('u1', 't2');
  if (!open.ok) throw open.problem;
  expect(open.value.todayExecution).toBeNull();
});
