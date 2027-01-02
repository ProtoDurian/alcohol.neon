import type { PlanRes } from '../../api/zinc';

function count(n: number, one: string) {
  return `${n} ${one}${n === 1 ? '' : 's'}`;
}
export function hasStrava(p: PlanRes) {
  return p.features?.includes('proof.strava') ?? false;
}
export function planPerks(p: PlanRes) {
  const perks = [
    p.habitsUnlimited || p.habitsMax == null ? 'Unlimited habits' : `Up to ${count(p.habitsMax, 'habit')}`,
    `${count(p.skipsMonthly, 'skip')} each month`,
  ];
  if (p.vacationWindowsYearly > 0) perks.push(`${count(p.vacationWindowsYearly, 'vacation')} a year`);
  if (hasStrava(p)) perks.push('Strava proof');
  return perks;
}
export type CompareRow = { key: string; label: string; values: (string | boolean)[] };
export function compareRows(plans: PlanRes[]): CompareRow[] {
  return [
    {
      key: 'habits',
      label: 'Habits',
      values: plans.map(p => (p.habitsUnlimited || p.habitsMax == null ? 'No limit' : String(p.habitsMax))),
    },
    { key: 'skips', label: 'Skips a month', values: plans.map(p => String(p.skipsMonthly)) },
    { key: 'vacations', label: 'Vacations a year', values: plans.map(p => String(p.vacationWindowsYearly)) },
    {
      key: 'days',
      label: 'Vacation days',
      values: plans.map(p => (p.vacationWindowsYearly === 0 || !p.vacationMaxDays ? '–' : String(p.vacationMaxDays))),
    },
    { key: 'freezes', label: 'Freezes, up to', values: plans.map(p => String(p.freezeBase)) },
    { key: 'strava', label: 'Strava proof', values: plans.map(hasStrava) },
  ];
}
