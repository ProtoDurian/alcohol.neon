// STUB S5
import type { TodayPlan } from '../features/dashboard/todayPlan';

export class WidgetService {
  static readonly instance = new WidgetService();
  async sync(_plan: TodayPlan): Promise<void> {}
  async cacheAuth(_options: { baseUrl: string; token: string | null; userId: string | null }): Promise<void> {}
}
