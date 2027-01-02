import { expect, test } from 'bun:test';
import { Err, Ok, Problem } from '../../src/core/problem';
import type { Friend, FriendRepository, FriendRequests } from '../../src/data/contracts';
import {
  friendsSummary,
  pickedFriends,
  pickerView,
  selectRows,
  stillFriends,
  togglePick,
} from '../../src/features/friends/friendPickerRules';
import { friendActionFor, inviteCodeFrom, inviteLink } from '../../src/features/friends/friendRelation';
import { FriendsController, friendSince, inviteResultMessage } from '../../src/features/friends/friendsController';

const pad = (n: number) => String(n).padStart(2, '0');
const friends = (n: number): Friend[] =>
  Array.from({ length: n }, (_, i) => ({ userId: `u${pad(i + 1)}`, username: `f${pad(i + 1)}`, sinceUtc: null }));

test('friendsSummary: 0, 1, 2, 3, 4 and 20 names', () => {
  expect(friendsSummary([])).toBe('None');
  expect(friendsSummary(['Sam'])).toBe('Tell Sam');
  expect(friendsSummary(['Sam', 'Bea'])).toBe('Tell Sam and 1 more');
  expect(friendsSummary(['Bea', 'Sam', 'Eli'])).toBe('Tell Bea and 2 more');
  expect(friendsSummary(['a', 'b', 'c', 'd'])).toBe('Tell 4 friends');
  expect(friendsSummary(friends(20).map(f => f.username))).toBe('Tell 20 friends');
});

test('picker: over the cap Select all hides and a search small enough offers the results', () => {
  const all = friends(25);
  const view = pickerView(all, [], '', false);
  expect(view.count).toBe('0 of 20 selected');
  expect(view.selectAll).toBeNull();
  expect(view.clearAll).toBe(false);
  expect(view.note).toBe('Pick up to 20. Search to select a smaller group.');
  const found = pickerView(all, [], 'F1', false);
  expect(found.selectAll).toBe('Select results');
  expect(found.note).toBeNull();
  expect(selectRows([], found.rows)).toHaveLength(10);
});

test('picker: 20 is the limit, deselecting frees a place, order is the pick order', () => {
  const all = friends(25);
  let picked: string[] = [];
  for (const f of all.slice(0, 20)) picked = togglePick(picked, f.userId);
  expect(pickerView(all, picked, '', false).note).toBe('20 is the limit. Deselect someone to add another.');
  expect(togglePick(picked, 'u21')).toEqual(picked);
  picked = togglePick(togglePick(picked, 'u01'), 'u21');
  expect(pickedFriends(picked, all).at(-1)?.userId).toBe('u21');
});

test('picker: search keeps picks, Selected shows only them, lost friends drop', () => {
  const all = friends(5);
  expect(pickerView(all, ['u01'], '05', false).rows.map(f => f.username)).toEqual(['f05']);
  expect(pickerView(all, ['u02', 'u04'], '', true).rows.map(f => f.username)).toEqual(['f02', 'f04']);
  expect(pickerView(all, [], 'zzz', false).rows).toEqual([]);
  expect(stillFriends(['u02', 'gone'], all)).toEqual(['u02']);
});

test('invite codes, links and actions', () => {
  expect(inviteCodeFrom(' https://t.lazytax.club/f/AB23cdefgh?x=1 ')).toBe('ab23cdefgh');
  expect(inviteCodeFrom('t.lazytax.club/f/ab23')).toBe('ab23');
  expect(inviteCodeFrom('abc')).toBeNull();
  expect(inviteCodeFrom('not a code')).toBeNull();
  expect(inviteLink('ab23', { base: 'https://argon.test/' })).toBe('https://argon.test/f/ab23');
  expect(['none', 'outgoing', 'incoming', 'friend', 'new'].map(friendActionFor)).toEqual([
    'add',
    'cancel',
    'accept',
    'none',
    'none',
  ]);
  expect(friendSince(new Date(2027, 0, 2))).toBe('Friends since Sat, Jan 2');
});

test('invite result never claims a friendship zinc did not', () => {
  expect(inviteResultMessage(new Ok('friend'))).toBe('You’re now friends.');
  expect(inviteResultMessage(new Ok('outgoing'))).toBe('Friend request sent. You’ll be friends once they accept.');
  expect(inviteResultMessage(new Err(Problem.local('Bad', { status: 400 })))).toBe(
    'That’s your own invite. Send it to a friend instead.',
  );
  expect(inviteResultMessage(new Err(Problem.local('Not Found', { status: 404 })))).toBeNull();
});

const offline = () => new Err(Problem.local('Offline', { status: 503 }));

function repository(change: Partial<FriendRepository> = {}) {
  const state: { friends: Friend[]; requests: FriendRequests } = {
    friends: [],
    requests: { incoming: [{ userId: 'u9', username: 'Sam', requestId: 'r1', createdAtUtc: null }], outgoing: [] },
  };
  const repo: FriendRepository = {
    search: async () => new Ok([]),
    friends: async () => new Ok(state.friends),
    remove: async () => new Ok(undefined),
    requests: async () => new Ok(state.requests),
    sendRequest: async () => new Ok('outgoing'),
    resolve: async () => new Ok(undefined),
    createInvite: async () => new Ok({ code: 'ab23' }),
    acceptInvite: async () => new Ok('outgoing'),
    ...change,
  };
  return { repo, state };
}

test('controller: a failed action keeps its error only when the lists do not show it done', async () => {
  const { repo, state } = repository({ resolve: async () => offline() });
  const c = new FriendsController(repo, 'me');
  await c.load();
  expect(c.phase).toBe('ready');
  expect(await c.accept('u9')).toBe(false);
  expect(c.actionDoing).toBe('accept Sam');
  expect(c.actionError?.status).toBe(503);
  expect(c.isBusy('u9')).toBe(false);

  repo.resolve = async () => {
    state.requests = { incoming: [], outgoing: [] };
    return offline();
  };
  expect(await c.accept('u9')).toBe(true);
  expect(c.actionError).toBeNull();
});

test('controller: first load failure is the page, a later one is a card', async () => {
  const { repo, state } = repository({ friends: async () => offline() });
  const c = new FriendsController(repo, 'me');
  await c.load();
  expect(c.phase).toBe('error');
  repo.friends = async () => new Ok(state.friends);
  await c.load();
  expect(c.phase).toBe('ready');
  repo.friends = async () => offline();
  await c.load();
  expect(c.phase).toBe('ready');
  expect(c.actionDoing).toBe('refresh Friends');
});

test('controller: search waits for 2 characters and a newer query wins', async () => {
  const asked: string[] = [];
  const { repo } = repository({
    search: async (_, q) => {
      asked.push(q);
      return new Ok([{ userId: 'u2', username: q, relation: 'none' }]);
    },
  });
  const c = new FriendsController(repo, 'me');
  c.search('a');
  expect(c.searching).toBe(false);
  c.search('ab');
  c.search('abc ');
  expect(c.searching).toBe(true);
  await Bun.sleep(350);
  expect(asked).toEqual(['abc']);
  expect(c.results[0]?.username).toBe('abc');
  c.dispose();
});
