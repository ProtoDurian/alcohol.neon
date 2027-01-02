import { expect, test } from 'bun:test';
import { Err, Ok, Problem } from '../../src/core/problem';
import type { FriendRepository, InboxItem, InboxRepository } from '../../src/data/contracts';
import { InboxController } from '../../src/features/inbox/inboxController';
import { inboxKindOf } from '../../src/features/inbox/inboxKind';

const item = (kind: string, data: string | null = null, actorUserId: string | null = null): InboxItem => ({
  id: 'n1',
  kind,
  title: 't',
  body: 'b',
  actorUserId,
  data,
  createdAtUtc: null,
  readAtUtc: null,
  read: false,
});

test('kinds, with unreadable data plain', () => {
  expect(inboxKindOf(item('friend_request', '{"requestId":"r1"}'))).toEqual({ type: 'friendRequest', requestId: 'r1' });
  expect(inboxKindOf(item('friend_request', 'nonsense'))).toEqual({ type: 'plain' });
  expect(inboxKindOf(item('friend_accepted', null, 'u2'))).toEqual({ type: 'friendAccepted', friendUserId: 'u2' });
  expect(inboxKindOf(item('strava_done', '{}'))).toEqual({ type: 'stravaDone', sportType: null });
  expect(inboxKindOf(item('unknown_event', '{}'))).toEqual({ type: 'plain' });
});

function controller(resolve: Problem | null, stillOpen: boolean) {
  const inbox = {
    list: async () => new Ok([item('friend_request')]),
    markRead: async () => new Ok(undefined),
  } as unknown as InboxRepository;
  const friends = {
    resolve: async () => (resolve ? new Err(resolve) : new Ok(undefined)),
    requests: async () => new Ok({ incoming: stillOpen ? [{ requestId: 'r1' }] : [], outgoing: [] }),
  } as unknown as FriendRepository;
  return new InboxController(inbox, friends, 'me');
}

test('a lost answer that took effect is no error', async () => {
  const c = controller(new Problem('Offline', { type: 'neon:offline' }), false);
  await c.load();
  await c.answer(c.items[0], 'r1', { accept: true });
  expect(c.actionError).toBeNull();
});

test('a lost answer with the request still open offers a retry', async () => {
  const c = controller(new Problem('Offline', { type: 'neon:offline' }), true);
  await c.load();
  await c.answer(c.items[0], 'r1', { accept: false });
  expect(c.actionDoing).toBe('decline the request');
});

test('an answer marks the notification read', async () => {
  const c = controller(null, false);
  await c.load();
  await c.answer(c.items[0], 'r1', { accept: true });
  expect(c.answerFor('n1')).toBe('accepted');
  expect(c.hasUnread).toBe(false);
});
