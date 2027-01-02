// STUB S1
import type { HabitOverviewHabitRes as Habit } from '../../api/zinc';

export type TodayItem = { habit: Habit; deadline: Date | null };
export type TodayPlan = { todo: TodayItem[]; done: TodayItem[]; next: TodayItem | null; scheduled: number };
export function sortTimeLabel(_habit: Habit): string | null {
  return null;
}
export function stakeLine(_habit: Habit, _stakes: boolean): string | null {
  return null;
}
