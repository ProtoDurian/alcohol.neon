import { expect, test } from 'bun:test';
import { NfcDeepLinkService } from '../../src/features/nfc/deepLinks';
import { handleIntent, subscribeIntents } from '../../src/features/nfc/intents';

test('cold links wait for the listener and warm links keep the current route', () => {
  const received: string[] = [];
  const first = 'https://tag.test/t/12345678';
  expect(handleIntent(first, true)).toBe('/');
  const stop = subscribeIntents(url => received.push(url));
  const warm = [
    'https://tag.test/c/abcdef',
    'https://tag.test/f/abc123',
    'app://scan?v=1',
    'app://quest?id=q1',
    'app://strava?result=connected',
  ];
  for (const url of warm) expect(handleIntent(url, false)).toBeNull();
  expect(handleIntent('/settings', false)).toBe('/settings');
  expect(received).toEqual([first, ...warm]);
  stop();
});

import { Err, Ok, Problem } from '../../src/core/problem';
import { decodeNdefUriPayload, tagIdFromUrl } from '../../src/features/nfc/ndefUri';
import { inspectRecords } from '../../src/features/nfc/scan';
import { completeTag, scheduledOnDate } from '../../src/features/nfc/tapComplete';
import type { SessionController } from '../../src/session/controller';

const base = 'https://tag.test/t/';
const id = '3f9c2b7e-1a2b-4c3d-8e9f-0a1b2c3d4e5f';
const payload = (code: number, rest: string) => Uint8Array.from([code, ...new TextEncoder().encode(rest)]);
test('URI payload expands HTTPS and accepts uncompressed URLs', () => {
  expect(decodeNdefUriPayload(payload(4, `tag.test/t/${id}`))).toBe(base + id);
  expect(decodeNdefUriPayload(payload(0, base + id))).toBe(base + id);
  expect(decodeNdefUriPayload(new Uint8Array())).toBeNull();
});
test('only the tag host, path and valid id', () => {
  for (const url of [base + id, `${base + id}/`, `http://tag.test/t/${id}`, `https://www.tag.test/t/${id}`])
    expect(tagIdFromUrl(url, base)).toBe(id);
  for (const url of [
    `https://evil.test/t/${id}`,
    `https://other.test/t/${id}`,
    `https://tag.test/x/${id}`,
    base,
    `${base}ab`,
    `${base + id}/extra`,
    'not a url at all ://',
    `${base}abc_def_ghi`,
  ])
    expect(tagIdFromUrl(url, base)).toBeNull();
});
test('reuse our tags, read blanks and require permission before overwriting', () => {
  const ours = { tnf: 1 as const, type: [85], payload: [...payload(4, `tag.test/t/${id}`)] };
  const foreign = { ...ours, payload: [...payload(4, `other.test/t/${id}`)] };
  expect(inspectRecords([foreign, ours], base, true, 'candidate', true)).toEqual({
    kind: 'lazytax',
    tagId: id,
    provisioned: false,
  });
  expect(inspectRecords([], base, true)).toEqual({ kind: 'blank' });
  expect(inspectRecords([], base, false, 'candidate')).toEqual({ kind: 'unusable' });
  expect(inspectRecords([foreign], base, false, 'candidate', true)).toEqual({ kind: 'unusable' });
  expect(inspectRecords([foreign], base, true, 'candidate')).toEqual({ kind: 'foreignWritable' });
  for (const records of [[], [foreign]])
    expect(inspectRecords(records, base, true, 'candidate', true)).toEqual({
      kind: 'lazytax',
      tagId: 'candidate',
      provisioned: true,
    });
});
test('notify and consume a parked tag once, ignore unrelated URLs, keep newest', () => {
  const links = new NfcDeepLinkService(base);
  let notifications = 0;
  links.subscribe(() => notifications++);
  for (const url of ['https://tag.test/billing', `https://other.test/t/${id}`, `${base}x`]) links.receive(url);
  expect(notifications).toBe(0);
  expect(links.pendingTagId).toBeNull();
  links.receive(base + id);
  expect(links.pendingTagId).toBe(id);
  expect(notifications).toBe(1);
  expect(links.consume()).toBe(id);
  expect(links.pendingTagId).toBeNull();
  expect(links.consume()).toBeNull();
  links.receive(base + id);
  links.receive(`${base}aaaabbbb-cccc-dddd`);
  expect(links.pendingTagId).toBe('aaaabbbb-cccc-dddd');
});
test('invite hosts, case and widget links', () => {
  const links = new NfcDeepLinkService(base, 'https://invite.test/');
  for (const url of [
    'https://other.test/f/abc123',
    'https://tag.test/x/abc123',
    `https://invite.test/t/${id}`,
    'https://other.test/c/Quest123',
    'https://tag.test/quest?code=Quest123',
    'https://tag.test/quest?id=q1',
    'app://quest?code=x',
  ])
    links.receive(url);
  expect(links.hasQuest).toBeFalse();
  expect(links.pendingTagId).toBeNull();
  expect(links.pendingInviteCode).toBeNull();
  for (const host of ['tag.test', 'invite.test']) {
    links.receive(`https://${host}/f/AB23cdefgh/`);
    expect(links.consumeInvite()).toBe('ab23cdefgh');
    expect(links.pendingInviteCode).toBeNull();
    links.receive(`https://${host}/c/k7Pq2XwT9a`);
    expect(links.pendingInviteCode).toBeNull();
    expect(links.consumeQuest()).toEqual({ code: 'k7Pq2XwT9a', id: null });
    expect(links.hasQuest).toBeFalse();
  }
  links.receive('app://quest?code=k7Pq2XwT9a');
  expect(links.consumeQuest()).toEqual({ code: 'k7Pq2XwT9a', id: null });
  links.receive('app://quest?id=q1');
  expect(links.consumeQuest()).toEqual({ code: null, id: 'q1' });
  links.receive('app://scan?v=v1');
  expect(links.consumeScan()).toBe('v1');
});
test('cold quest waits for switch, off drops links, tags still work', () => {
  let notify = () => {};
  const feature = {
    known: false,
    value: false,
    subscribe: (fn: () => void) => {
      notify = fn;
      return () => {};
    },
  };
  const links = new NfcDeepLinkService(base, undefined, feature);
  const answer = (value: boolean) => {
    feature.known = true;
    feature.value = value;
    notify();
  };
  links.receive('https://tag.test/c/k7Pq2XwT9a');
  expect(links.hasQuest).toBeFalse();
  expect(links.consumeQuest()).toEqual({ code: null, id: null });
  answer(true);
  expect(links.hasQuest).toBeTrue();
  expect(links.consumeQuest()).toEqual({ code: 'k7Pq2XwT9a', id: null });
  links.receive('app://quest?id=q1');
  answer(false);
  expect(links.hasQuest).toBeFalse();
  links.receive('https://tag.test/c/k7Pq2XwT9a');
  links.receive('app://quest?id=q1');
  links.receive(base + id);
  expect(links.pendingTagId).toBe(id);
  answer(true);
  expect(links.hasQuest).toBeFalse();
  feature.known = false;
  links.receive('app://quest?id=q1');
  answer(false);
  answer(true);
  expect(links.hasQuest).toBeFalse();
  links.dispose();
});
test('server date is dd-MM-yyyy, including Sunday and malformed dates', () => {
  expect(scheduledOnDate(['Saturday'], '11-07-2026')).toBeTrue();
  expect(scheduledOnDate(['Monday', 'Friday'], '11-07-2026')).toBeFalse();
  expect(
    scheduledOnDate(['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'], '11-07-2026'),
  ).toBeTrue();
  expect(scheduledOnDate(['Saturday', 'Sunday'], '09-08-2026')).toBeTrue();
  expect(scheduledOnDate([], '11-07-2026')).toBeFalse();
  expect(scheduledOnDate(['Saturday'], 'not-a-date')).toBeFalse();
  expect(scheduledOnDate(['Saturday'], '2026-07-11')).toBeFalse();
});

test('quest links open Today, then the waiting tag and friend invite are consumed once', () => {
  const links = new NfcDeepLinkService(base);
  links.receive(base + id);
  links.receive('https://tag.test/f/ABC123');
  links.receive('https://tag.test/c/Quest123');
  expect(links.consumeDestination()).toEqual({ screen: 'today' });
  expect(links.consumeDestination()).toEqual({ screen: 'tap-complete', tagId: id });
  expect(links.consumeDestination()).toEqual({ screen: 'friends', inviteCode: 'abc123' });
  links.receive('app://quest?id=q1');
  expect(links.consumeDestination()).toEqual({ screen: 'today' });
  expect(links.consumeDestination()).toBeNull();
});

test('check-in recovers a lost response without sending a second completion', async () => {
  let attempts = 0;
  const session = {
    userId: 'user',
    nfcTags: {
      resolve: async () =>
        new Ok({
          today: '11-07-2026',
          habitVersion: { id: 'version', daysOfWeek: ['Saturday'], task: 'Walk' },
          todayExecution: attempts ? { status: 'succeeded' } : null,
        }),
    },
    executions: {
      complete: async () => {
        attempts++;
        return new Err(Problem.local('Connection lost'));
      },
    },
  } as unknown as SessionController;
  expect(await completeTag(session, id)).toMatchObject({ title: 'Done!' });
  expect(await completeTag(session, id)).toMatchObject({ title: 'Already done today' });
  expect(attempts).toBe(1);
});
