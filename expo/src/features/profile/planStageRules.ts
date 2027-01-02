import type { PlanRes } from '../../api/zinc';
import { hasStrava } from '../subscription/planPerks';

export const hintKey = 'me.seePro';
/** Days of use before Free sees the hint. */
export const daysBeforeHint = 7;

export function stageTier(tier?: string | null) {
  const t = tier?.toLowerCase();
  return t === 'free' || t === 'pro' || t === 'ultimate' ? t : null;
}
export function roomLine(next?: PlanRes | null) {
  return !next || next.habitsUnlimited || next.habitsMax == null
    ? 'Want room for more habits?'
    : `Want room for ${next.habitsMax} habits?`;
}
export function planLine(plan: PlanRes) {
  const habits =
    plan.habitsUnlimited || plan.habitsMax == null
      ? 'No habit limit'
      : `Up to ${plan.habitsMax} habit${plan.habitsMax === 1 ? '' : 's'}`;
  const skips = `${plan.skipsMonthly} skip${plan.skipsMonthly === 1 ? '' : 's'} a month`;
  return hasStrava(plan) ? `${habits}, ${skips} and Strava.` : `${habits} and ${skips}.`;
}
export const thanks = (name: string | null) => (name ? `Thank you, ${name}!` : 'Thank you!');
export function firstName(name?: string | null) {
  return name?.trim().split(/\s+/)[0] || null;
}
