import type { HabitOverviewHabitRes as Habit } from '../../api/zinc';
import { tryParseStandardDate } from '../../core/dateFormat';
import { formatMoney } from './owed';

type State = 'todo' | 'done' | 'skipped' | 'frozen' | 'vacation' | 'settled' | 'rest' | 'paused' | 'unknown';
const states: Record<string, State> = {
  succeeded: 'done',
  skip: 'skipped',
  frozen: 'frozen',
  vacation: 'vacation',
  failed: 'settled',
};
export type TodayItem = { habit: Habit; state: State; deadline: Date | null; open: boolean; closed: boolean };
export function rowStreak({ habit, state }: TodayItem) {
  return ['done', 'todo', 'vacation', 'skipped', 'frozen'].includes(state) ? habit.status.currentStreak : 0;
}
export type TodayPlan = {
  items: TodayItem[];
  todo: TodayItem[];
  done: TodayItem[];
  next: TodayItem | null;
  scheduled: number;
};

function parseClockMinutes(value?: string | null) {
  const [hour, minute] = value?.split(':') ?? [];
  if (!hour || !minute || ![hour, minute].every(part => /^[+-]?\d+$/.test(part))) return null;
  const h = Number(hour),
    m = Number(minute);
  return h < 0 || h > 23 || m < 0 || m > 59 ? null : h * 60 + m;
}
export const sortTimeOf = (h: Habit) => parseClockMinutes(h.habitTime) ?? parseClockMinutes(h.notificationTime);
function scheduled(h: Habit) {
  const date = tryParseStandardDate(h.status.today);
  return !date || !!h.days?.[date.getDay()];
}
export function todayStateOf(h: Habit, status?: string | null): State {
  if (!h.enabled) return 'paused';
  if (!tryParseStandardDate(h.status.today) || status == null) return 'unknown';
  return Object.hasOwn(states, status) ? states[status] : scheduled(h) ? 'todo' : 'rest';
}
export function userOrder(habits: Habit[], order: string[] = []) {
  const moved = new Map(order.map((id, index) => [id, index]));
  const ranks = new Map(habits.map((h, index) => [h, moved.get(h.id ?? '') ?? moved.size + (h.sortOrder ?? index)]));
  return (a: Habit, b: Habit) => {
    const byRank = (ranks.get(a) ?? 0) - (ranks.get(b) ?? 0);
    const x = a.id ?? '',
      y = b.id ?? '';
    return byRank || (x < y ? -1 : x > y ? 1 : 0);
  };
}
export function buildTodayPlan(
  habits: Habit[],
  loadedAt: Date,
  status: (habit: Habit) => string | null | undefined = h => h.status.todayStatus,
  order?: string[],
): TodayPlan {
  const byUser = userOrder(habits, order);
  const sorted = [...habits].sort((a, b) => (sortTimeOf(a) ?? 1440) - (sortTimeOf(b) ?? 1440) || byUser(a, b));
  const items: TodayItem[] = [];
  for (const habit of sorted) {
    const state = todayStateOf(habit, status(habit));
    if (state === 'rest' || (state === 'paused' && !scheduled(habit))) continue;
    const open = state === 'todo';
    const closed = state !== 'unknown' && state !== 'paused' && !open;
    const deadline = open
      ? (habit.todayDeadlineUtc ?? new Date(loadedAt.getTime() + habit.timeLeftToEodMinutes * 60000))
      : null;
    items.push({ habit, state, open, closed, deadline });
  }
  const todo = items.filter(i => i.open),
    done = items.filter(i => i.closed);
  return { items, todo, done, next: todo[0] ?? null, scheduled: todo.length + done.length };
}
/** The check-ins of this screen that were on their way (sent), and are accepted now. */
export function justDone(items: TodayItem[], sent: string[], saving: string[]) {
  return items.flatMap(({ habit: { id }, state }) =>
    id && state === 'done' && sent.includes(id) && !saving.includes(id) ? [id] : [],
  );
}
export const proofLabel = (h: Habit) => (h.proof === 'nfc' ? 'NFC tag' : h.proof === 'strava' ? 'Strava' : null);
export function sortTimeLabel(h: Habit) {
  const m = sortTimeOf(h);
  return m == null ? null : [Math.floor(m / 60), m % 60].map(n => String(n).padStart(2, '0')).join(':');
}
export function stakeShort(h: Habit, stakes: boolean) {
  return stakes && h.stake.amount > 0 ? `${formatMoney(h.stake.amount, h.stake.currency)} at stake` : null;
}
export function stakeLine(h: Habit, stakes: boolean) {
  if (!stakes || h.stake.amount <= 0) return null;
  return `${`${h.stake.currency ?? ''} ${h.stake.amount.toFixed(2)}`.trim()} to ${h.charity?.name ?? 'charity'} if you miss`;
}
export function leftToGo(left: number, total: number, firstDay: boolean) {
  if (!total) return 'nothing due';
  if (!left) return 'all done!';
  if (firstDay && left === total) return 'start here';
  const words = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten'];
  return `${words[left] ?? left} to go`;
}
export function skipConfirmMessage(left: number, total: number) {
  return left <= 1
    ? 'This uses your last skip this month.'
    : `This uses 1 skip. You’ll have ${left - 1} of ${total} left this month.`;
}

/** The order the sections of Today come in, 50 ms apart, as in Flutter's list. */
export function sectionSteps(on: {
  banners: number;
  visit: boolean;
  empty: boolean;
  hint: boolean;
  first: boolean;
  later: boolean;
  expanded: boolean;
  plan: boolean;
}) {
  const billing = on.banners;
  const start = billing + 1;
  if (on.empty) {
    const empty = start + Number(on.visit);
    return { billing, visit: start, hint: start, list: empty, plan: empty + 1, nets: empty + 1 };
  }
  const list = start + Number(on.hint);
  const finished = Number(on.later);
  const plan = list + (on.first ? 1 + finished * (1 + Number(on.expanded)) : finished);
  return { billing, visit: start, hint: start, list, plan, nets: plan + Number(on.plan) };
}
