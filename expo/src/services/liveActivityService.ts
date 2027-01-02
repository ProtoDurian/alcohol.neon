// STUB S5
import type { TodayPlan } from '../features/dashboard/todayPlan';

export class LiveActivityService {
  static readonly instance = new LiveActivityService();
  async show(_plan: TodayPlan): Promise<void> {}
}
