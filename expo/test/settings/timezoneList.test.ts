import { describe, expect, test } from 'bun:test';
import { bundledTimezones, timezoneCity, timezoneGroups } from '../../src/features/settings/timezoneList';

describe('timezone list', () => {
  test('names the city', () => {
    expect(timezoneCity('America/New_York')).toBe('New York');
    expect(timezoneCity('UTC')).toBe('UTC');
  });
  test('groups by region and searches with spaces', () => {
    const ids = ['America/New_York', 'Asia/Singapore', 'UTC'];
    expect(timezoneGroups(ids, '').map(([region]) => region)).toEqual(['America', 'Asia', 'Other']);
    expect(timezoneGroups(ids, ' new york ')).toEqual([['America', ['America/New_York']]]);
    expect(timezoneGroups(ids, 'zzz')).toEqual([]);
  });
  test('the bundled list is whole', () => {
    expect(bundledTimezones()).toContain('Asia/Singapore');
    expect(bundledTimezones()).toContain('UTC');
  });
});
