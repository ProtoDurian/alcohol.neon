import { describe, expect, test } from 'bun:test';
import type { TodayPlan } from '../../src/features/dashboard/todayPlan';
import { WidgetService, widgetSchedule } from '../../src/services/widgetService';

const item = (version: string, proof: string, deadline: Date | null) => ({
  habit: { name: 'Read', proof, version: { id: version } },
  deadline,
});
const plan = {
  todo: [item('v1', 'nfc', new Date('2026-06-15T15:59:00Z'))],
  done: [item('v2', 'manual', null)],
  next: null,
  scheduled: 2,
} as unknown as TodayPlan;

describe('WidgetService', () => {
  test("writes Today's habits the way the widget reads them", () => {
    const schedule = widgetSchedule(plan, new Date(2026, 5, 15, 9));
    expect(schedule).toMatchObject({ date: '2026-06-15', done: 1, total: 2 });
    expect(schedule.items).toMatchObject([
      { id: 'v1', name: 'Read', done: false, proof: 'nfc', deadline: '2026-06-15T15:59:00.000Z' },
      { id: 'v2', name: 'Read', done: true },
    ]);
  });

  test('clears the account and swallows a phone without widgets', async () => {
    const saved: Record<string, string | null>[] = [];
    await new WidgetService({ save: async values => void saved.push(values) }).clear();
    expect(Object.values(saved[0]).every(v => v === null)).toBe(true);
    expect(saved[0]).toHaveProperty('zinc_token');
    await new WidgetService({
      save: async () => {
        throw new Error('no widgets');
      },
    }).cacheAuth({ baseUrl: 'https://zinc.invalid', token: null, userId: null });
  });
});
