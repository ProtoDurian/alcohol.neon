import { describe, expect, test } from 'bun:test';
import type { PlanRes } from '../../src/api/zinc';
import { firstName, planLine, roomLine, stageTier, thanks } from '../../src/features/profile/planStageRules';

const plan = (over: Partial<PlanRes>) =>
  ({ habitsMax: 12, habitsUnlimited: false, skipsMonthly: 6, ...over }) as PlanRes;

describe('plan stage words', () => {
  test('says what the plan holds', () => {
    expect(planLine(plan({}))).toBe('Up to 12 habits and 6 skips a month.');
    expect(planLine(plan({ habitsUnlimited: true, skipsMonthly: 1 }))).toBe('No habit limit and 1 skip a month.');
    expect(planLine(plan({ habitsMax: 1 }))).toBe('Up to 1 habit and 6 skips a month.');
  });
  test('offers room for the next plan', () => {
    expect(roomLine(plan({}))).toBe('Want room for 12 habits?');
    expect(roomLine(plan({ habitsUnlimited: true }))).toBe('Want room for more habits?');
    expect(roomLine(null)).toBe('Want room for more habits?');
  });
  test('only known tiers have a sign', () => {
    expect(stageTier('Pro')).toBe('pro');
    expect(stageTier('other')).toBeNull();
    expect(stageTier(null)).toBeNull();
  });
  test('thanks by first name', () => {
    expect(thanks(firstName('Alex Tan'))).toBe('Thank you, Alex!');
    expect(thanks(firstName('  '))).toBe('Thank you!');
  });
});
