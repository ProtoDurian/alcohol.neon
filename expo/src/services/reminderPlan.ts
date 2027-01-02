import type { HabitOverviewHabitRes as Habit } from '../api/zinc';
import { StakesFeature } from '../config/features';
import { tryParseStandardDate } from '../core/dateFormat';

export const settledDayStatuses = new Set(['succeeded', 'skip', 'frozen', 'vacation', 'failed']);
export const reminderHorizon = 7 * 86_400_000;
// iOS silently drops pending notifications past 64.
export const maxPendingReminders = 64;
export const lastCallTime: [number, number] = [21, 0];
export const lastCallLatest: [number, number] = [19, 0];

export type ZonedTime = {
  instant: Date;
  zone: string;
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
};
export type PlannedReminder = { habit: Habit; at: ZonedTime; lastCall: boolean; title: string; body: string };

const formats = new Map<string, Intl.DateTimeFormat>();
function wallClock(zone: string, instant: number) {
  let format = formats.get(zone);
  if (!format) {
    format = new Intl.DateTimeFormat('en-US', {
      timeZone: zone,
      hourCycle: 'h23',
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: 'numeric',
      second: 'numeric',
    });
    formats.set(zone, format);
  }
  const parts = Object.fromEntries(format.formatToParts(instant).map(p => [p.type, Number(p.value)]));
  return {
    year: parts.year,
    month: parts.month,
    day: parts.day,
    hour: parts.hour % 24,
    minute: parts.minute,
    second: parts.second,
  };
}
function offsetAt(zone: string, instant: number) {
  const w = wallClock(zone, instant);
  return Date.UTC(w.year, w.month - 1, w.day, w.hour, w.minute, w.second) - Math.floor(instant / 1000) * 1000;
}
export function zonedTime(zone: string, year: number, month: number, day: number, hour: number, minute: number) {
  const wall = Date.UTC(year, month - 1, day, hour, minute);
  const first = offsetAt(zone, wall);
  const instant = wall - offsetAt(zone, wall - first);
  const { second: _, ...shown } = wallClock(zone, instant);
  return { instant: new Date(instant), zone, ...shown } satisfies ZonedTime;
}

const pad = (n: number) => String(n).padStart(2, '0');
export const reminderDay = (habitId: string, at: ZonedTime) => `${habitId}|${at.year}-${pad(at.month)}-${pad(at.day)}`;

type Slot = { habit: Habit; index: number; at: ZonedTime; lastCall: boolean; count: boolean };

export function planReminders(
  habits: Habit[],
  {
    now,
    todayStatus,
    horizon = reminderHorizon,
    max = maxPendingReminders,
  }: {
    now: Date;
    todayStatus?: (habit: Habit) => string | null | undefined;
    horizon?: number;
    max?: number;
  },
): PlannedReminder[] {
  const until = now.getTime() + horizon;
  const plan: Slot[] = [];
  habits.forEach((h, index) => {
    if (!h.enabled) return;
    const time = parseReminderTime(h.notificationTime);
    const days = h.days;
    const zone = h.timezone;
    if (!time || !days || !zone) return;
    let local: ReturnType<typeof wallClock>;
    try {
      local = wallClock(zone, now.getTime());
    } catch (error) {
      // Invalid habit data must not be scheduled in the device's zone.
      if (error instanceof RangeError) return;
      throw error;
    }
    const status = todayStatus?.(h) ?? h.status.todayStatus;
    const settled = h.status.isCompleteToday || (status != null && settledDayStatuses.has(status));
    const serverDay = settled ? tryParseStandardDate(h.status.today) : null;
    const settledDay = !settled
      ? null
      : serverDay
        ? Date.UTC(serverDay.getFullYear(), serverDay.getMonth(), serverDay.getDate())
        : Date.UTC(local.year, local.month - 1, local.day);
    const lastCall = time[0] * 60 + time[1] <= lastCallLatest[0] * 60 + lastCallLatest[1];
    // The count is right only up to the first day still open.
    let countDay = true;
    for (let offset = 0; offset <= Math.floor(horizon / 86_400_000); offset++) {
      const day = new Date(Date.UTC(local.year, local.month - 1, local.day + offset));
      if (!days[day.getUTCDay()]) continue;
      if (settledDay === day.getTime()) continue;
      const times: [[number, number], boolean][] = [[time, false]];
      if (lastCall) times.push([lastCallTime, true]);
      for (const [[hour, minute], last] of times) {
        const at = zonedTime(zone, day.getUTCFullYear(), day.getUTCMonth() + 1, day.getUTCDate(), hour, minute);
        if (at.instant.getTime() <= now.getTime() || at.instant.getTime() > until) continue;
        plan.push({ habit: h, index, at, lastCall: last, count: countDay && !last });
      }
      countDay = false;
    }
  });
  plan.sort((a, b) => a.at.instant.getTime() - b.at.instant.getTime());
  while (plan.length > max) {
    const last = plan.findLastIndex(s => s.lastCall);
    if (last < 0) break;
    plan.splice(last, 1);
  }
  return words(plan.slice(0, max));
}

export const everydayLines = [
  'You vs "later". Who wins today?',
  'Your excuse called. We hung up.',
  'Psst. This is the sign you were waiting for.',
  'You said today. Today says hi.',
  'Future you is watching. Give them a wave.',
  'You said you wanted big things. The couch disagrees.',
  'Big dreams. 0 reps today. Plot twist?',
  "Scrolling doesn't count as proof. We checked.",
  'Bold move: planning a glow-up and skipping today.',
  'Your goals left you on read. Reply?',
  'The "I\'ll start Monday" club meets every day. Skip the meeting?',
  "Successful people do the boring part. Here's the boring part.",
  'Motivation clocked out. Discipline is still here.',
];
export const lastCallLines = ['Last call. Today closes at midnight.', 'Midnight shuts the door. Slip in now?'];
export const moneyLines = [
  'Your money wants to stay home. Help it out?',
  'You bet on yourself. Go and win it.',
  'The lazy tax is due.',
];
export const zeroLines = ['Day 1 is up for grabs. Want it?', "0 is a boring number. Let's make it 1."];
export const wispLines = [
  "I'm a sloth and even I showed up.",
  'I came down from my tree for this. Your turn.',
  "I'm not staring. OK, I'm staring.",
];
export const countLines = (n: number) => [
  `${n} done. ${n + 1} has a nice ring to it.`,
  `${n} and counting. How far can you take this?`,
];

export function reminderTitle(name?: string | null) {
  const habit = name?.trim() || 'Habit';
  if (habit.length >= 20) return habit;
  return /[.!?]$/.test(habit) ? `${habit} You in?` : `${habit}. You in?`;
}

function words(slots: Slot[]): PlannedReminder[] {
  const used = new Map<number, Set<number>>();
  return slots.map(s => {
    const h = s.habit;
    const day = Math.floor(Date.UTC(s.at.year, s.at.month - 1, s.at.day) / 86_400_000);
    const turn = day + s.index;
    const id = h.id ?? h.name ?? '';
    const streak = h.status.currentStreak;
    let title = reminderTitle(h.name);
    let body: string;
    if (s.lastCall) body = lastCallLines[turn % 2];
    else if (StakesFeature.value && h.stake.amount > 0 && roll(id, day, 'money') % 3 === 0)
      body = moneyLines[turn % moneyLines.length];
    else if (s.count && streak >= 3) body = countLines(streak)[turn % 2];
    else if (s.count && streak === 0) body = zeroLines[turn % 2];
    else if (roll(id, day, 'wisp') % 8 === 0) {
      title = `Wisp: ${h.name?.trim() || 'Habit'}`;
      body = wispLines[turn % 3];
    } else {
      const taken = used.get(day) ?? new Set<number>();
      used.set(day, taken);
      let pick = turn % everydayLines.length;
      for (let k = 0; k < everydayLines.length; k++) {
        const i = (turn + k) % everydayLines.length;
        if (!taken.has(i)) {
          pick = i;
          break;
        }
      }
      taken.add(pick);
      body = everydayLines[pick];
    }
    return { habit: h, at: s.at, lastCall: s.lastCall, title, body };
  });
}

// FNV-1a, so one habit on one day rolls the same on every sync.
function roll(id: string, day: number, salt: string) {
  const text = `${id}|${day}|${salt}`;
  let x = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) x = Math.imul(x ^ text.charCodeAt(i), 0x01000193) >>> 0;
  return x;
}

export function parseReminderTime(hhmmss?: string | null): [number, number] | null {
  const parts = hhmmss?.split(':') ?? [];
  if (parts.length < 2 || !parts.slice(0, 2).every(p => /^\s*[+-]?\d+\s*$/.test(p))) return null;
  return [Number(parts[0]), Number(parts[1])];
}
