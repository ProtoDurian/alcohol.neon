import type { HabitExecutionRes } from '../api/zinc';
import type { Problem } from '../core/problem';
export const isNoOpenDay = (p: Problem) =>
  p.status === 404 && (p.type.includes('habit_day_not_open') || p.type.includes('entity_not_found'));
export const settledByOtherProof = (r: HabitExecutionRes) => (r.settledBy === 'manual' ? null : (r.settledBy ?? null));
