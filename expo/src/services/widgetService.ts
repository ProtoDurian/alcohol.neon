import type { TodayPlan } from '../features/dashboard/todayPlan';
import { sortTimeLabel } from '../features/dashboard/todayPlan';

export interface WidgetPlatform {
  /** A null value removes its key. Redraws the widgets. */
  save(values: Record<string, string | null>): Promise<void>;
}

const phone: WidgetPlatform = {
  async save(values) {
    const { requireNativeModule } = require('expo') as typeof import('expo');
    await requireNativeModule<WidgetPlatform>('NeonWidgets').save(values);
  },
};

const pad = (n: number) => String(n).padStart(2, '0');

// What TodayWidget.kt reads. `id` is the habit version its Check in posts to.
export function widgetSchedule(plan: TodayPlan, now: Date) {
  return {
    date: `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`,
    done: plan.done.length,
    total: plan.scheduled,
    items: [
      ...plan.todo.map(i => {
        const time = sortTimeLabel(i.habit);
        return {
          id: i.habit.version.id,
          name: i.habit.name ?? 'Habit',
          done: false,
          deadline: i.deadline?.toISOString(),
          proof: i.habit.proof === 'nfc' ? 'nfc' : 'manual',
          ...(time ? { time } : {}),
        };
      }),
      ...plan.done.map(i => ({ id: i.habit.version.id, name: i.habit.name ?? 'Habit', done: true })),
    ],
  };
}

export class WidgetService {
  static readonly instance = new WidgetService();
  constructor(private readonly platform: WidgetPlatform = phone) {}

  private async save(values: Record<string, string | null>) {
    try {
      await this.platform.save(values);
    } catch {
      // Widgets are optional.
    }
  }

  clear() {
    return this.save({
      today_schedule: null,
      zinc_base: null,
      zinc_token: null,
      zinc_uid: null,
      pending_id: null,
      pending_at: null,
      failed_id: null,
    });
  }

  sync(plan: TodayPlan) {
    return this.save({ today_schedule: JSON.stringify(widgetSchedule(plan, new Date())) });
  }

  cacheAuth({ baseUrl, token, userId }: { baseUrl: string; token: string | null; userId: string | null }) {
    return this.save({ zinc_base: baseUrl, zinc_token: token, zinc_uid: userId });
  }
}
