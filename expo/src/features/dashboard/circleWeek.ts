import type { CircleProgressRes, PerfectWeekRes } from '../../api/zinc';
import type { TodayPlan } from './todayPlan';
export type CircleMember = {
  name: string;
  percent: number;
  rest: boolean;
  me?: boolean;
  done?: number;
  counted?: number;
};
export type WeekDay = 'perfect' | 'pending' | 'notPerfect' | 'rest';
export type PerfectWeek = { days: WeekDay[]; today: number; earns: boolean; start?: string | null };
export function perfectWeek(r: PerfectWeekRes): PerfectWeek | null {
  if (r.days?.length !== 7) return null;
  const today = r.days.findIndex(d => d.date === r.today);
  const days = r.days.map<WeekDay>(({ state }) =>
    state === 'perfect' || state === 'pending' ? state : state === 'not_perfect' ? 'notPerfect' : 'rest',
  );
  return { days, today: today < 0 ? new Date().getDay() : today, earns: r.earnsThisWeek, start: r.weekStart };
}
export function circleMember(r: CircleProgressRes): CircleMember {
  const rest = r.scheduledCount <= 0;
  return { name: r.username ?? '', rest, percent: rest ? 0 : Math.round((100 * r.doneCount) / r.scheduledCount) };
}
export function myMember(plan: TodayPlan): CircleMember {
  const counted = plan.items.filter(i => ['todo', 'done', 'frozen', 'settled'].includes(i.state)).length;
  const done = plan.items.filter(i => i.state === 'done').length;
  return {
    name: 'You',
    me: true,
    rest: !counted,
    done,
    counted,
    percent: counted ? Math.round((100 * done) / counted) : 0,
  };
}
export function circleOrder(friends: CircleMember[], faces = false) {
  const group = (m: CircleMember) => (m.rest ? 3 : m.percent <= 0 ? 1 : !faces && m.percent >= 100 ? 2 : 0);
  return [...friends].sort((a, b) => group(a) - group(b) || b.percent - a.percent);
}
export const circleFriendLabel = (f: CircleMember) =>
  f.rest ? `${f.name}, nothing due today` : `${f.name}, ${Math.max(0, Math.min(100, f.percent))} percent done today`;
export const ringValue = (n: number) => (n <= 0 ? 0 : n >= 100 ? 1 : Math.max(0.08, Math.min(0.92, n / 100)));
const count = (days: WeekDay[]) => days.filter(d => d === 'perfect').length;
const label = (n: number) => `${n} perfect day${n === 1 ? '' : 's'}`;
export function weekTitle(days: WeekDay[]) {
  const n = count(days);
  return n && days.every(d => d === 'perfect' || d === 'rest') ? 'Perfect week!' : label(n);
}
export function weekLine({ days, today, earns }: PerfectWeek, full: boolean) {
  const n = count(days);
  if (days.includes('notPerfect')) return 'A new week starts Sunday.';
  if (days[today] === 'pending') return `Finish today for number ${n + 1}.`;
  const left = days.slice(today + 1).filter(d => d === 'pending').length;
  if (!left) {
    if (!n) return 'Nothing due this week.';
    if (!earns) return 'Every day done.';
    return full ? 'Your freezes are full.' : 'Your freeze comes when the week ends.';
  }
  const lead = days[today] === 'rest' ? 'Rest day.' : 'Day complete.';
  const more = n ? `${label(n)} so far, ${left} more` : `${left} day${left === 1 ? '' : 's'} to go`;
  return `${lead} ${more} ${earns && !full ? 'to earn a freeze' : 'for a perfect week'}.`;
}
