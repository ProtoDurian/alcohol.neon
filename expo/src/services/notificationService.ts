// STUB S5
import type { HabitOverviewHabitRes as Habit } from '../api/zinc';

export class NotificationService {
  static readonly instance = new NotificationService();
  async syncHabits(
    _habits: Habit[],
    _options: { isCurrent?: () => boolean; todayStatus?: (habit: Habit) => string | null | undefined } = {},
  ): Promise<void> {}
  async requestPermission(): Promise<boolean> {
    return false;
  }
}
