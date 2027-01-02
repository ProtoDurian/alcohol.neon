import { expect, test } from 'bun:test';
import { ApiClient } from '../src/api/client';
import { decodeConfigurationRes, decodeInfo } from '../src/api/zinc';
import { formatStandardDate, tryParseStandardDate } from '../src/core/dateFormat';
import { ErrorLog } from '../src/core/errorLog';
import { ErrorWords } from '../src/core/errorWords';
import { Problem } from '../src/core/problem';

test('local dates round trip and reject overflow', () => {
  const date = new Date(2024, 1, 29);
  expect(formatStandardDate(date)).toBe('29-02-2024');
  expect(tryParseStandardDate('29-02-2024')).toEqual(date);
  for (const raw of [null, '', '2024-02-29', '31-02-2026', '29-02-2025', '00-01-2026', '01-13-2026', 'bad'])
    expect(tryParseStandardDate(raw)).toBeNull();
});
test('zinc models distinguish optional, required and instant fields', () => {
  const res = decodeConfigurationRes({
    principal: { id: 'c1', timezone: 'Asia/Singapore' },
    charity: { id: 'ch1', name: 'A', countries: ['SG'] },
  });
  expect(res.charity?.countries).toEqual(['SG']);
  expect(res.principal.defaultCharityId).toBeNull();
  expect(() => decodeConfigurationRes({})).toThrow();
  expect(decodeInfo({ timeStamp: '2026-01-02T00:00:00Z' }).timeStamp).toBeInstanceOf(Date);
});
test('codes, nested errors and app words', () => {
  const p = Problem.fromJson({
    type: 'https://example.test/docs/v1/validation_error',
    data: { errors: { task: 'bad' } },
    title: 'Private',
  });
  expect(p.errors).toEqual({ task: ['bad'] });
  expect(ErrorWords.of(p).scenario).toBe('fix');
  expect(ErrorWords.of(p).headline).toBe('Check one thing');
  expect(new Problem('Crash', { status: 500, type: 'https://tools.ietf.org/html/rfc9110' }).codeLabel).toBe(
    'server_error',
  );
  expect(ErrorWords.of(new Problem('Private', { type: 'neon:offline' }), { doing: 'tick Run' }).headline).toBe(
    'Couldn’t tick Run',
  );
});
test('GET retries once, writes do not, failures logged once', async () => {
  ErrorLog.clear();
  let calls = 0;
  const api = new ApiClient(
    'https://example.test',
    async () => 'token',
    undefined,
    async () => {
      calls++;
      throw new TypeError('Network request failed');
    },
  );
  const r = await api.get('/api/v1.0/Habit/u1', String);
  expect(calls).toBe(2);
  expect(r.ok).toBeFalse();
  if (!r.ok) {
    expect(r.problem.request).toBe('GET /api/v1.0/Habit/{id}');
    expect(r.problem.reference).toMatch(/^[0-9A-F]{4}-[0-9A-F]{4}$/);
    expect(ErrorLog.of(r.problem)?.tries).toBe(2);
  }
  await api.put('/test', null, String);
  expect(calls).toBe(3);
  expect(ErrorLog.entries).toHaveLength(2);
});
test('a refused write retries with a new bearer and the same trace', async () => {
  const sent: RequestInit[] = [];
  const api = new ApiClient(
    'https://example.test',
    async () => 'old',
    async () => 'new',
    async (_, init) => {
      sent.push(init);
      return new Response('', { status: sent.length === 1 ? 401 : 204 });
    },
  );
  expect((await api.post('/test', null, () => {})).ok).toBeTrue();
  expect(sent[0].body).toBe('{}');
  expect(sent[1].headers).toMatchObject({
    Authorization: 'Bearer new',
    traceparent: new Headers(sent[0].headers).get('traceparent'),
  });
});
test('proxy text stays out of cards and retry seconds are bounded', async () => {
  const api = new ApiClient(
    'https://example.test',
    async () => null,
    undefined,
    async () => new Response('<html>private</html>', { status: 429, headers: { 'retry-after': '9999' } }),
  );
  const res = await api.get('/test', String, { requiresAuth: false });
  if (res.ok) throw new Error('expected failure');
  expect(ErrorWords.of(res.problem).line).toBe('Wait 3600 seconds, then try again.');
});
test('Zinc error words use codes and never show the server message', () => {
  const problem = (code: string, data: Record<string, unknown> = {}) =>
    new Problem('private', { type: `https://example.test/docs/v1/${code}`, detail: 'private', status: 400, data });
  expect(ErrorWords.of(problem('file_too_large')).headline).toBe('That file is too big');
  expect(ErrorWords.of(problem('invalid_file_ext')).headline).toBe('That file won’t work');
  expect(
    ErrorWords.of(problem('tier_insufficient', { limitKey: 'ent.habits.max', limitValue: 3 }), {
      planName: 'Ultimate',
    }),
  ).toMatchObject({ line: 'Your plan has 3 habits.', action: 'ok', second: null });
  expect(ErrorWords.of(problem('habit_day_not_open', { dayStatus: 'done' }), { name: 'Read' }).headline).toBe(
    'Read is already ticked',
  );
  expect(ErrorWords.of(problem('account_deletion_blocked'), { stakes: false }).action).toBe('getHelp');
  expect(ErrorWords.of(problem('account_deletion_blocked'), { stakes: true }).action).toBe('seeOwed');
  expect(ErrorWords.of(new Problem('private', { type: 'neon:nfc', data: { reason: 'cancelled' } })).silent).toBeTrue();
});
test('a repeated token does not retry and server trace wins', async () => {
  let calls = 0;
  const api = new ApiClient(
    'https://example.test',
    async () => 'token',
    undefined,
    async () => {
      calls++;
      return Response.json(
        { title: 'private', traceId: '00-abcdef0123456789abcdef0123456789-0123456789abcdef-01' },
        { status: 401 },
      );
    },
  );
  const res = await api.get('/test', String);
  if (res.ok) throw new Error('expected failure');
  expect(res.problem.reference).toBe('ABCD-EF01');
  expect(res.problem.status).toBe(401);
  expect(calls).toBe(1);
});
test('a warm-up sends no bearer and a missing token stops before the request', async () => {
  let calls = 0;
  const api = new ApiClient(
    'https://example.test',
    async () => null,
    undefined,
    async (_, init) => {
      calls++;
      expect(new Headers(init.headers).has('authorization')).toBeFalse();
      throw new TypeError('offline');
    },
  );
  await api.warmUp();
  const result = await api.get('/test', String);
  if (result.ok) throw new Error('expected failure');
  expect(result.problem.code).toBe('neon:unauthenticated');
  expect(calls).toBe(1);
});
