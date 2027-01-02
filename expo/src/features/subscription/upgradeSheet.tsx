import type { PlanRes } from '../../api/zinc';
import type { Navigation } from '../../ui';
import type { SubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';
export type PlanLimit = 'habits' | 'skips' | 'vacations' | 'vacationLength' | 'strava';
export function upgradeLine(limit: PlanLimit, current: PlanRes | null, next: PlanRes) {
  const name = tierLabel(next.key ?? '');
  switch (limit) {
    case 'habits':
      if (next.habitsUnlimited || next.habitsMax == null) return `${name} gives you unlimited habits.`;
      return current?.habitsMax != null && next.habitsMax <= current.habitsMax
        ? null
        : `${name} gives you ${next.habitsMax}.`;
    case 'skips':
      return current && next.skipsMonthly <= current.skipsMonthly
        ? null
        : `${name} gives you ${next.skipsMonthly} each month.`;
    case 'vacations':
      return current && next.vacationWindowsYearly <= current.vacationWindowsYearly
        ? null
        : `${name} gives you ${next.vacationWindowsYearly} a year${next.vacationMaxDays == null ? '' : `, up to ${next.vacationMaxDays} days each`}.`;
    case 'vacationLength':
      return next.vacationMaxDays == null ||
        (current?.vacationMaxDays != null && next.vacationMaxDays <= current.vacationMaxDays)
        ? null
        : `${name} allows up to ${next.vacationMaxDays} days per vacation.`;
    case 'strava':
      return 'It comes with Pro and Ultimate.';
  }
}
type Props = {
  limit: PlanLimit;
  title: string;
  message: string;
  note?: string | null;
  controller?: SubscriptionController | null;
};
export async function showUpgradeSheet(nav: Navigation, props: Props) {
  await nav.open('upgrade', props);
}
export function UpgradeSheet(_props: Props) {
  return null;
}
