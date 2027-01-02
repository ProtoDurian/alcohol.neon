import { expect, test } from 'bun:test';
import { NoStakeWords } from '../../src/config/features';
import { BillingNoticeMemory } from '../../src/features/subscription/billingNotices';
import { freezePerk, freezeRules, freezeSummary } from '../../src/features/subscription/freezePolicy';
import { HintStore } from '../../src/features/subscription/hintStore';
import { compareRows, planPerks } from '../../src/features/subscription/planPerks';
import { tierMeets } from '../../src/features/subscription/tier';
import { upgradeLine } from '../../src/features/subscription/upgradeSheet';

test('tier gating allows unknown or missing values', () => {
  expect(tierMeets('free', 'pro')).toBeFalse();
  for (const tier of ['pro', 'ultimate', 'Pro', 'enterprise', null]) expect(tierMeets(tier, 'pro')).toBeTrue();
  expect(tierMeets('free', null)).toBeTrue();
});
test('Not now hides a hint for 30 days, then for good', async () => {
  let saved: string | null = null;
  const storage = {
    read: async () => saved,
    write: async (_key: string, value: string | null) => {
      saved = value;
    },
  };
  const store = (userId = 'user-1') => new HintStore(userId, { storage });
  const day = new Date(2027, 0, 1);
  const after = (days: number) => new Date(day.getTime() + days * 86400000);
  const hints = store();
  expect(await hints.due('plan', day)).toBeTrue();
  await hints.notNow('plan', day);
  expect(await hints.due('plan', after(29))).toBeFalse();
  expect(await hints.due('plan', after(30))).toBeTrue();
  expect(await store().due('plan', after(1))).toBeFalse();
  expect(await store('user-2').due('plan', day)).toBeTrue();
  await hints.notNow('plan', after(30));
  expect(await store().due('plan', after(430))).toBeFalse();
});
const pro = {
  key: 'pro',
  priceCents: 499,
  habitsMax: 12,
  habitsUnlimited: false,
  skipsMonthly: 6,
  vacationWindowsYearly: 2,
  freezeBase: 3,
  features: ['proof.strava'],
};
test('upgrade line follows the limit and older plans without a length', () => {
  const free = { ...pro, skipsMonthly: 3, vacationWindowsYearly: 0 };
  const next = { ...pro, skipsMonthly: 5, vacationMaxDays: 14 };
  expect(upgradeLine('skips', free, next)).toBe('Pro gives you 5 each month.');
  expect(upgradeLine('vacations', free, next)).toBe('Pro gives you 2 a year, up to 14 days each.');
  expect(upgradeLine('vacationLength', next, { ...next, key: 'ultimate', vacationMaxDays: 30 })).toBe(
    'Ultimate allows up to 30 days per vacation.',
  );
  for (const limit of ['skips', 'vacations', 'vacationLength'] as const)
    expect(upgradeLine(limit, next, next)).toBeNull();
  expect(upgradeLine('vacations', free, pro)).toBe('Pro gives you 2 a year.');
  expect(upgradeLine('vacationLength', free, pro)).toBeNull();
});
test('plan notes follow the day, tier and user', async () => {
  let raw: string | null = null;
  const memory = new BillingNoticeMemory({
    storage: {
      read: async () => raw,
      write: async (_, value) => {
        raw = value;
      },
    },
  });
  const day = (offset: number) => new Date(2027, 0, 1 + offset);
  expect(await memory.upgradeNote('a', day(0))).toBeTrue();
  await memory.upgradeNotNow('a', day(0));
  memory.forget();
  expect(await memory.upgradeNote('a', day(0))).toBeFalse();
  expect(await memory.upgradeNote('a', day(29))).toBeFalse();
  expect(await memory.upgradeNote('a', day(30))).toBeTrue();
  expect(await memory.upgradeNote('a', day(30))).toBeTrue();
  await memory.upgradeNotNow('a', day(30));
  expect(await memory.upgradeNote('a', day(400))).toBeFalse();
  expect(await memory.upgradeNote('b', day(400))).toBeTrue();
  expect(await memory.thanksNote('a', 'pro', day(0))).toBeTrue();
  await memory.thanksOk('a', 'pro');
  expect(await memory.thanksNote('a', 'pro', day(0))).toBeFalse();
  expect(await memory.thanksNote('a', 'ultimate', day(0))).toBeTrue();
  expect(await memory.thanksNote('a', 'ultimate', day(1))).toBeFalse();
});
test('plan numbers follow zinc', () => {
  expect(planPerks(pro)).toEqual(['Up to 12 habits', '6 skips each month', '2 vacations a year', 'Strava proof']);
  expect(compareRows([pro]).map(row => row.values[0])).toEqual(['12', '6', '2', '–', '3', true]);
});
test('freeze rules follow the policy and known balance', () => {
  expect(freezeRules(null, [])).toBe(NoStakeWords.freezes);
  expect(freezePerk(pro)).toBeNull();
  expect(freezePerk({ ...pro, freezePolicy: 'starter-weekly-v1' })).toBe('Up to 3 freezes');
  expect(
    freezeRules('starter-weekly-v1', [{ ...pro, key: 'ultimate', priceCents: 799, freezeBase: 5 }, pro]),
  ).toContain('Your first upgrade from Pro to Ultimate adds 2.');
  expect(freezeSummary(null, { loading: false }).value).toBe('·');
  expect(freezeSummary(null, { loading: true }).value).toBe('…');
});

test('a late payment notice cannot leak across signed-in users', async () => {
  const saved = new Map<string, string>();
  const storage = {
    read: async (key: string) => saved.get(key) ?? null,
    write: async (key: string, value: string | null) => {
      if (value) saved.set(key, value);
    },
  };
  const first = new BillingNoticeMemory({ storage, user: 'first' });
  await first.closePaymentCard();
  const second = new BillingNoticeMemory({ storage, user: 'second' });
  expect(await second.paymentCardClosedToday()).toBeFalse();
  const pending = first.upgradeNote('first', new Date());
  first.forget(true);
  expect(await pending).toBeFalse();
  expect(await first.paymentCardClosedToday()).toBeFalse();
  expect(await second.upgradeNote('second', new Date())).toBeTrue();
});
