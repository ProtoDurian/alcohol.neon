import { StakesFeature } from '../config/features';
import type { TodayPlan } from '../features/dashboard/todayPlan';
import { stakeLine } from '../features/dashboard/todayPlan';

type NextUp = {
  showNextUp(values: Record<string, string | number | null>): Promise<void>;
  endNextUp(): Promise<void>;
};

function phone() {
  const { requireNativeModule } = require('expo') as typeof import('expo');
  return requireNativeModule<NextUp>('NeonWidgets');
}

export class LiveActivityService {
  static readonly instance = new LiveActivityService();
  // Off, as in Flutter. While off, show ends what an older build left.
  static readonly enabled: boolean = false;

  constructor(private readonly platform: () => NextUp = phone) {}

  async show(plan: TodayPlan) {
    const next = plan.next;
    const versionId = next?.habit.version.id;
    if (!LiveActivityService.enabled || !next || !versionId || !next.deadline) return this.end();
    try {
      await this.platform().showNextUp({
        versionId,
        name: next.habit.name ?? 'Habit',
        deadlineMs: next.deadline.getTime(),
        stake: stakeLine(next.habit, StakesFeature.value),
        done: plan.done.length,
        total: plan.scheduled,
      });
    } catch {
      // Optional.
    }
  }

  async end() {
    try {
      await this.platform().endNextUp();
    } catch {
      // Optional.
    }
  }
}
