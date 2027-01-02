import { expect, test } from 'bun:test';
import { ApiClient } from '../../src/api/client';
import type { CharityPrincipalRes } from '../../src/api/zinc';
import { repositories } from '../../src/data/repositories';
import {
  CharityCause,
  CharitySearch,
  charityCountryNames,
  countryName,
} from '../../src/features/charity/charitySearch';
import { HabitDraft } from '../../src/features/habit/habitDraft';
import { requestFor } from '../../src/features/habit/saveHabit';

function repo(reply: (u: URL) => Promise<CharityPrincipalRes[]>) {
  return repositories(
    new ApiClient(
      'https://zinc.test',
      async () => null,
      undefined,
      async path => Response.json(await reply(new URL(path))),
    ),
  ).charities;
}
test('asks for 51, shows 50 and sorts by name then ID', async () => {
  let asked: URL | undefined;
  const s = new CharitySearch({
    charities: repo(async u => {
      asked = u;
      return [
        ...Array.from({ length: 51 }, (_, i) => ({ id: `c${50 - i}`, name: 'Name' })),
        { id: 'b', name: 'apple' },
      ];
    }),
  });
  await s.search();
  expect(asked?.searchParams.get('Limit')).toBe('51');
  expect(s.more).toBeTrue();
  expect(s.results).toHaveLength(50);
  expect(s.results?.slice(0, 3).map(c => c.id)).toEqual(['b', 'c0', 'c1']);
  s.dispose();
});
test('saved charity moves first only when returned and unfiltered', async () => {
  const s = new CharitySearch({
    savedId: 's',
    charities: repo(async () => [
      { id: 'a', name: 'Apple' },
      { id: 's', name: 'Zoo' },
    ]),
  });
  await s.search();
  expect(s.results?.map(c => c.id)).toEqual(['s', 'a']);
  s.setCountry('SG');
  await s.search();
  expect(s.results?.map(c => c.id)).toEqual(['a', 's']);
  s.dispose();
  const missing = new CharitySearch({ savedId: 's', charities: repo(async () => [{ id: 'a', name: 'Apple' }]) });
  await missing.search();
  expect(missing.more).toBeFalse();
  expect(missing.results?.map(c => c.id)).toEqual(['a']);
  missing.dispose();
});
test('keeps last results while busy and drops older answer', async () => {
  const slow = Promise.withResolvers<CharityPrincipalRes[]>();
  const s = new CharitySearch({
    charities: repo(async u => {
      const name = u.searchParams.get('Name');
      return name === 'old' ? slow.promise : [{ id: name ?? 'all', name: name ?? 'All' }];
    }),
  });
  await s.search();
  expect(s.results?.[0].id).toBe('all');
  s.setName('old');
  const old = s.search();
  expect(s.busy).toBeTrue();
  expect(s.results?.[0].id).toBe('all');
  s.setName('new');
  await s.search();
  slow.resolve([{ id: 'old', name: 'Old' }]);
  await old;
  expect(s.results?.[0].id).toBe('new');
  expect(s.busy).toBeFalse();
  s.dispose();
});
test('names countries and unknown codes', () => {
  expect(Object.keys(charityCountryNames)).toHaveLength(60);
  expect(countryName('SG')).toBe('Singapore');
  expect(countryName('QQ')).toBe('QQ');
  expect(CharityCause.from({ key: 'water', name: 'Society > Clean Water' })).toEqual(
    new CharityCause('water', 'Clean Water', 'Society'),
  );
});

test('the picked charity id goes into the create and edit requests, even with a different saved charity', async () => {
  const search = new CharitySearch({
    savedId: 'old',
    charities: repo(async () => [
      { id: 'old', name: 'One' },
      { id: 'picked', name: 'Two' },
    ]),
  });
  await search.search();
  const draft = new HabitDraft();
  draft.stakeCents = 250;
  draft.charityId = search.results?.[1]?.id ?? null;
  expect(requestFor(draft, 'UTC').charityId).toBe('picked');
  expect(requestFor(draft, 'UTC', '3.00').charityId).toBe('picked');
  expect(requestFor(draft, 'UTC', '0').charityId).toBeNull();
  search.dispose();
});
